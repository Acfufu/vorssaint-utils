// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum AgentConnectionTests {
    static func run(_ suite: TestSuite) {
        gemini(suite)
        scanner(suite)
        lifecycle(suite)
        gateway(suite)
        for language in AppLanguage.allCases {
            let words = AgentConnectionStrings.catalog[language] ?? []
            suite.expect(words.count == AgentConnectionStrings.Key.allCases.count && words.allSatisfy { !$0.isEmpty },
                         "connection copy covers every key in \(language.rawValue)")
        }
        suite.expect(MagpieReadOnlyClient.endpoint(port: "0") == nil
                     && MagpieReadOnlyClient.endpoint(port: "65536") == nil
                     && MagpieReadOnlyClient.endpoint(port: "3425/path") == nil,
                     "gateway endpoint accepts only a valid loopback port")
        let backup = SettingsBackupSupport.exportKeys()
        suite.expect(backup.contains(DefaultsKey.notchAgentsGemini) && backup.contains(DefaultsKey.notchAgentsMagpie)
                     && !backup.contains(DefaultsKey.notchAgentsGeminiRoot)
                     && !backup.contains(DefaultsKey.notchAgentsMagpiePort),
                     "source preferences travel but machine-specific directories and ports stay local")
    }

    private static let stamp = "2026-10-23T03:00:00Z"
    private static func session(input: Int = 100) -> Data {
        Data("""
        {"sessionId":"s","directories":["/example/project"],"messages":[
        {"id":"a","type":"gemini","timestamp":"\(stamp)","model":"gemini-2.5-pro","content":"PRIVATE","tokens":{"input":\(input),"cached":60,"output":8,"thoughts":2,"tool":5}},
        {"id":"b","type":"gemini","timestamp":"\(stamp)","model":"gemini-2.5-pro","tokens":{"input":100,"cached":60,"output":8,"thoughts":2,"tool":5}}]}
        """.utf8)
    }

    private static func gemini(_ suite: TestSuite) {
        do {
            let records = try GeminiReader.records(session(), jsonLines: false, since: .distantPast)
            suite.expect(records.count == 2 && Set(records.map(\.0)).count == 2,
                         "Gemini equal usage and equal timestamps from distinct messages count independently")
            suite.expect(records.allSatisfy { $0.1.tokens == AgentTokens(input: 45, cacheRead: 60, output: 10, reasoning: 2) },
                         "Gemini cached input is a subset of prompt; thoughts are billed output exactly once")
            suite.expect(records.allSatisfy { $0.1.project == "project" && !$0.1.sourceID.isEmpty },
                         "Gemini preserves explicit project and native response identity without content")
            let data = Data("""
            {"sessionId":"s","projectHash":"h"}
            {"id":"a","type":"gemini","timestamp":"\(stamp)","model":"gemini-2.5-pro","tokens":{"input":100,"output":1}}
            {"id":"a","type":"gemini","timestamp":"\(stamp)","model":"gemini-2.5-pro","tokens":{"input":90,"output":2}}
            {"$patch":{"id":"a","tokens":{"input":80,"output":3}}}

            """.utf8)
            let revised = try GeminiReader.records(data, jsonLines: true, since: .distantPast)
            suite.expect(revised.count == 1 && revised.first?.1.tokens.input == 80 && revised.first?.1.tokens.output == 3,
                         "Gemini JSONL replay and downward corrections replace the same message")
            var state = AgentLogState()
            let entries = GeminiReader().parse(session(), state: &state, now: Date())
            suite.expect(entries.count == 2 && entries.allSatisfy { if case .usage = $0 { return true }; return false },
                         "Gemini accounting never manufactures task lifecycle or allowance events")
            let store = AgentUsageStore()
            store.apply(entries, file: "gemini-json-reader", provider: .gemini, tracksTurns: false, modified: Date())
            suite.expect(store.records.count == 2 && store.saved.records.isEmpty,
                         "Gemini identities reach the store and never enter the binary archive")
        } catch { suite.expect(false, "Gemini fixture decodes: \(error)") }
    }

    private static func scanner(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vorss-gemini-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let chats = root.appendingPathComponent("tmp/hash/chats")
        do {
            try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
            let file = chats.appendingPathComponent("session-test.json")
            try session().write(to: file)
            let scanner = GeminiReader.Scanner()
            let now = AgentTimestamp.parse(stamp)!
            suite.expect(scanner.read(root: root, now: now, shouldContinue: { false }).records.isEmpty,
                         "a cancelled source does not open or parse Gemini session files")
            let first = scanner.read(root: root, now: now)
            suite.expect(first.records.count == 2 && first.status.health == .ready,
                         "Gemini scanner discovers the shallow native chat layout")
            suite.expect(scanner.read(root: root, now: now).records == first.records,
                         "unchanged Gemini files do not add duplicate records")
            try session(input: 80).write(to: file, options: .atomic)
            let corrected = scanner.read(root: root, now: now)
            suite.expect(corrected.records.reduce(0) { $0 + $1.tokens.input } == 70,
                         "an atomically replaced Gemini document replaces its previous contribution")
            try Data("{partial".utf8).write(to: file)
            let broken = scanner.read(root: root, now: now)
            suite.expect(broken.status.health == .unreadable && broken.records == corrected.records,
                         "an incomplete Gemini write preserves last good counters and reports unreadable")
            try FileManager.default.removeItem(at: file)
            suite.expect(scanner.read(root: root, now: now).records.isEmpty,
                         "removing a Gemini source removes its contribution")
        } catch { suite.expect(false, "Gemini scanner fixture: \(error)") }
    }

    private final class ResultBox: @unchecked Sendable {
        let lock = NSLock()
        var reading: MagpieUsageReading?
        func store(_ value: MagpieUsageReading) { lock.withLock { reading = value } }
        func get() -> MagpieUsageReading? { lock.withLock { reading } }
    }

    private static func lifecycle(_ suite: TestSuite) {
        let domain = "com.vorssaint.tests.connections.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vorss-connections-\(UUID().uuidString)")
        let service = AgentConnectionsService(defaults: defaults, home: root)
        defer {
            service.stop()
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.register(defaults: Defaults.registeredDefaults)
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(true, forKey: DefaultsKey.notchAgentsEnabled)
        defaults.set(false, forKey: DefaultsKey.notchAgentsMagpie)
        let chats = root.appendingPathComponent(".gemini/tmp/hash/chats")
        do {
            try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
            // Use now for the coordinator's real 91-day window.
            let current = ISO8601DateFormatter().string(from: Date())
            let data = Data(String(decoding: session(), as: UTF8.self).replacingOccurrences(of: stamp, with: current).utf8)
            try data.write(to: chats.appendingPathComponent("session-test.json"))
            service.synchronize()
            pump { service.snapshot.gemini.count == 2 }
            suite.expect(service.snapshot.gemini.count == 2, "coordinator publishes discovered Gemini usage")
            service.pause()
            service.refresh(force: true)
            suite.expect(service.snapshot.gemini.count == 2, "pausing stops work and preserves the last snapshot")
            defaults.set(false, forKey: DefaultsKey.notchAgentsGemini)
            service.synchronize()
            pump { service.snapshot.statuses.contains { $0.id == "gemini" && $0.health == .disabled } }
            suite.expect(service.snapshot.gemini.isEmpty, "disabling Gemini removes its contribution and never scans its folder")
            service.stop()
            service.refresh(force: true)
            suite.expect(service.snapshot == AgentConnectionsSnapshot(), "stopped connections cannot publish new reads")
        } catch { suite.expect(false, "coordinator lifecycle fixture: \(error)") }
    }

    private static func pump(until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(3)
        while !condition() && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
    }
    private final class GatewayProtocol: URLProtocol {
        static var reject = ""
        static var malformed = false
        static let lock = NSLock()
        static var urls: [URLRequest] = []
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            Self.lock.withLock { Self.urls.append(request) }
            let path = request.url!.path
            let denied = Self.reject == path
            let body: String
            if Self.malformed { body = "{\"unexpected\":true}" }
            else if path.hasSuffix("/requests") {
                body = #"{"rows":[{"t":"2026-10-23T03:00:00Z","agent":"codex","provider":"openai","model":"example","in":10,"out":2,"cache_read":3,"cache_write":0,"priced":true,"cost":0.01}],"total":1}"#
            } else if path.hasSuffix("/quotas") {
                body = #"{"object":"list","data":[{"provider":"codex","name":"Codex","kind":"subscription","windows":[{"name":"5h","used":40,"remaining":60,"resetsAt":"2026-10-23T08:00:00Z"}]},{"provider":"example","name":"Example","kind":"balance","windows":null,"user":"private@example.invalid","error":"private upstream message"}]}"#
            } else { body = #"{"calls":1,"input":10,"output":2,"cache_read":3,"cache_write":0,"cost":0.01,"unpriced":0}"# }
            let response = HTTPURLResponse(url: request.url!, statusCode: denied ? 403 : 200, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type":"application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }
    private static func readGateway() -> MagpieUsageReading? {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GatewayProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let box = ResultBox(), finished = DispatchSemaphore(value: 0)
        Task.detached {
            box.store(await MagpieReadOnlyClient().read(base: URL(string: "http://127.0.0.1:3425")!, using: session))
            finished.signal()
        }
        guard finished.wait(timeout: .now() + 10) == .success else { return nil }
        return box.get()
    }
    private static func gateway(_ suite: TestSuite) {
        GatewayProtocol.reject = ""
        GatewayProtocol.malformed = false
        GatewayProtocol.lock.withLock { GatewayProtocol.urls = [] }
        let reading = readGateway()
        suite.expect(reading?.totals?.tokens == 15 && reading?.requests.count == 1
                     && reading?.quotas.first?.windows.first?.remaining == 60,
                     "gateway decodes the public usageapi ledger's lowercase rows/total and quota contracts")
        suite.expect(reading?.quotas.last?.hasError == true && reading?.quotas.last?.windows.isEmpty == true
                     && !String(describing: reading?.quotas).contains("private"),
                     "quota decoding supports absent windows and discards login identities and raw upstream errors")
        let requests = GatewayProtocol.lock.withLock { GatewayProtocol.urls }
        suite.expect(requests.count == 3 && requests.allSatisfy { $0.httpMethod == "GET" && $0.url?.host == "127.0.0.1" }
                     && requests.contains { $0.url?.query == "kept=1" },
                     "gateway reads loopback only and asks cached quotas without mutations or vendor refresh")
        suite.expect(requests.first { $0.url?.path.hasSuffix("/requests") == true }?.timeoutInterval == 25,
                     "a cold native ledger gets a bounded longer read budget than cached counters")
        GatewayProtocol.reject = "/v1/magpie/usage"
        let partial = readGateway()
        suite.expect(partial?.summaryHealth == .unauthorized && partial?.totals == nil
                     && partial?.requestsHealth == .ready && partial?.quotasHealth == .ready,
                     "a restricted summary does not hide independently available request and quota endpoints")
        GatewayProtocol.reject = ""
        GatewayProtocol.malformed = true
        suite.expect(readGateway()?.summaryHealth == .invalid,
                     "a successful HTTP status with unrelated JSON is not a successful connection")
        GatewayProtocol.malformed = false
    }
}
