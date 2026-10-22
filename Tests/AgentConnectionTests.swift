// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum AgentConnectionTests {
    static func run(_ suite: TestSuite) {
        gemini(suite)
        scanner(suite)
        lifecycle(suite)
        gateway(suite)
        gatewayRecovery(suite)
        phaseA(suite)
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
            let successfulTime = corrected.status.updatedAt
            try Data("{partial".utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(60)], ofItemAtPath: file.path)
            let broken = scanner.read(root: root, now: now)
            suite.expect(broken.status.health == .unreadable && broken.records == corrected.records,
                         "an incomplete Gemini write preserves last good counters and reports unreadable")
            suite.expect(broken.status.updatedAt == successfulTime,
                         "a malformed Gemini rewrite does not advance the last successful update time")
            try FileManager.default.removeItem(at: file)
            suite.expect(scanner.read(root: root, now: now).records.isEmpty,
                         "removing a Gemini source removes its contribution")
            let stream = chats.appendingPathComponent("session-stream.jsonl")
            let header = "{\"sessionId\":\"stream\"}\n"
            let message = "{\"id\":\"reply\",\"type\":\"gemini\",\"timestamp\":\"\(stamp)\",\"tokens\":{\"input\":100}}\n"
            try Data((header + message).utf8).write(to: stream)
            suite.expect(scanner.read(root: root, now: now).records.first?.tokens.input == 100,
                         "a new Gemini JSONL response appears on the next scan")
            let patch = "{\"$patch\":{\"id\":\"reply\",\"tokens\":{\"input\":80}}}\n"
            try Data((header + message + patch + "{\"$patch\":").utf8).write(to: stream)
            let growing = scanner.read(root: root, now: now)
            suite.expect(growing.status.health == .ready && growing.records.count == 1 && growing.records.first?.tokens.input == 80,
                         "streaming Gemini revisions replace usage and ignore an uncommitted trailing fragment")
            try Data((header + message + patch + "bad committed line\n").utf8).write(to: stream)
            let failedStream = scanner.read(root: root, now: now)
            suite.expect(failedStream.status.health == .unreadable && failedStream.records == growing.records,
                         "a committed bad JSONL line preserves the last complete reading")
            try Data((header + message).utf8).write(to: stream, options: .atomic)
            suite.expect(scanner.read(root: root, now: now).records.first?.tokens.input == 100,
                         "a repaired Gemini stream recovers without double-counting old revisions")
            let old = scanner.read(root: root, now: now.addingTimeInterval(92 * 86_400))
            suite.expect(old.records.isEmpty && old.status.health == .noData,
                         "unchanged cached records age out of the Gemini accounting window")
            let savedChats = root.appendingPathComponent("saved-chats")
            try FileManager.default.moveItem(at: chats, to: savedChats)
            try Data().write(to: chats)
            let directoryFailure = scanner.read(root: root, now: now.addingTimeInterval(92 * 86_400))
            suite.expect(directoryFailure.status.health == .unreadable && directoryFailure.records.isEmpty
                         && directoryFailure.status.updatedAt == old.status.updatedAt,
                         "directory failures retain successful timestamps and cannot resurrect expired cached usage")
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
            try Data(String(decoding: session(input: 80), as: UTF8.self).replacingOccurrences(of: stamp, with: current).utf8)
                .write(to: chats.appendingPathComponent("session-test.json"), options: .atomic)
            service.synchronize()
            pump { service.snapshot.gemini.reduce(0) { $0 + $1.tokens.input } == 70 }
            suite.expect(service.snapshot.gemini.reduce(0) { $0 + $1.tokens.input } == 70,
                         "resuming a paused source publishes changed Gemini counters once")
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
        static var offline = false
        static var empty = false
        static let lock = NSLock()
        static var urls: [URLRequest] = []
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            Self.lock.withLock { Self.urls.append(request) }
            if Self.offline {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
                return
            }
            let path = request.url!.path
            let denied = Self.reject == path
            let body: String
            if Self.malformed { body = "{\"unexpected\":true}" }
            else if Self.empty && path.hasSuffix("/requests") { body = #"{"rows":[],"total":0}"# }
            else if Self.empty && path.hasSuffix("/quotas") { body = #"{"object":"list","data":[]}"# }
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
        let unknown = MagpieUsageReading.Request(date: Date(), agent: "codex", provider: "session-unknown", model: "model",
            session: nil, input: 1, output: 0, cacheRead: 0, cacheWrite: 0, cost: nil, priced: false, source: "log")
        let known = MagpieUsageReading.Request(date: Date(), agent: "codex", provider: "openai", model: "model",
            session: nil, input: 1, output: 0, cacheRead: 0, cacheWrite: 0, cost: 0, priced: true, source: "log")
        suite.expect(unknown.knownProvider == nil && unknown.provider == "session-unknown" && known.knownProvider == "openai",
                     "native-log sentinel stays in the contract but never becomes a displayed supplier")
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
    private static func gatewayRecovery(_ suite: TestSuite) {
        let domain = "com.vorssaint.tests.connections-recovery.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.register(defaults: Defaults.registeredDefaults)
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(true, forKey: DefaultsKey.notchAgentsEnabled)
        defaults.set(true, forKey: DefaultsKey.notchAgentsMagpie)
        defaults.set(false, forKey: DefaultsKey.notchAgentsGemini)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GatewayProtocol.self]
        let session = URLSession(configuration: config)
        let service = AgentConnectionsService(defaults: defaults, gatewaySession: session)
        defer {
            service.stop()
            session.invalidateAndCancel()
            defaults.removePersistentDomain(forName: domain)
            GatewayProtocol.reject = ""
            GatewayProtocol.offline = false
            GatewayProtocol.empty = false
        }
        service.synchronize()
        pump { service.snapshot.magpie != nil }
        guard let first = service.snapshot.magpie else {
            suite.expect(false, "gateway coordinator publishes the initial reading")
            return
        }
        suite.expect(first.health == .ready && first.summaryUpdatedAt != nil
                     && first.requestsUpdatedAt != nil && first.quotasUpdatedAt != nil,
                     "successful gateway endpoints each carry their own successful timestamp")
        GatewayProtocol.reject = "/v1/magpie/usage/requests"
        service.refresh(force: true)
        pump { service.snapshot.magpie?.requestsHealth == .unauthorized }
        let partial = service.snapshot.magpie
        suite.expect(partial?.requests == first.requests && partial?.requestsUpdatedAt == first.requestsUpdatedAt
                     && partial?.requestsHealth == .unauthorized && partial?.summaryHealth == .ready
                     && service.snapshot.statuses.first { $0.id == "magpie" }?.health == .partial,
                     "partial gateway denial retains only last successful requests and reports partial availability")
        GatewayProtocol.offline = true
        service.refresh(force: true)
        pump { service.snapshot.magpie?.summaryHealth == .offline }
        suite.expect(service.snapshot.magpie?.totals == partial?.totals
                     && service.snapshot.magpie?.quotas == partial?.quotas
                     && service.snapshot.magpie?.summaryUpdatedAt == partial?.summaryUpdatedAt
                     && service.snapshot.magpie?.quotasUpdatedAt == partial?.quotasUpdatedAt
                     && service.snapshot.magpie?.requestsHealth == .offline
                     && service.snapshot.statuses.first { $0.id == "magpie" }?.health == .offline,
                     "complete gateway failure preserves each payload while replacing all endpoint health states")
        GatewayProtocol.offline = false
        GatewayProtocol.reject = ""
        GatewayProtocol.empty = true
        service.pause()
        service.synchronize()
        pump { service.snapshot.magpie?.health == .ready }
        suite.expect(service.snapshot.magpie?.requests.isEmpty == true
                     && service.snapshot.magpie?.quotas.isEmpty == true
                     && service.snapshot.magpie?.requestCount == 0,
                     "resume retries immediately and valid empty endpoint successes clear retained rows")
        let date = first.summaryUpdatedAt!
        suite.expect(MagpieUsageReading.displayHealth(.ready, updatedAt: date, now: date.addingTimeInterval(601)) == .stale
                     && MagpieUsageReading.displayHealth(.ready, updatedAt: date, now: date.addingTimeInterval(30)) == .ready
                     && MagpieUsageReading.displayHealth(.unauthorized, updatedAt: date, now: date.addingTimeInterval(601)) == .unauthorized,
                     "old readings become stale without hiding the actual access failure")
        defaults.set("invalid", forKey: DefaultsKey.notchAgentsMagpiePort)
        service.synchronize()
        suite.expect(service.snapshot.magpie == nil,
                     "changing gateway configuration clears readings from the previous source")
    }

    private static func phaseA(_ suite: TestSuite) {
        suite.expect(Set(AgentAdapterDescriptor.all.map(\.provider)) == Set(AgentProvider.allCases),
                     "every installed adapter has an explicit capability descriptor")
        let gemini = AgentAdapterDescriptor.descriptor(for: .gemini)
        suite.expect(gemini.capabilities.contains(.usage) && !gemini.capabilities.contains(.taskEvents)
                     && !gemini.capabilities.contains(.allowance)
                     && AgentAdapterDescriptor.all.allSatisfy { !$0.capabilities.contains(.openApplication) },
                     "capabilities never promise Gemini tasks/allowance or unsupported application restoration")
        let domain = "com.vorssaint.tests.phase-a.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.register(defaults: Defaults.registeredDefaults)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vorss-phase-a-\(UUID().uuidString)")
        let custom = root.appendingPathComponent("custom-sessions")
        let service = AgentConnectionsService(defaults: defaults, home: root)
        defer { service.stop(); defaults.removePersistentDomain(forName: domain); try? FileManager.default.removeItem(at: root) }
        do {
            try FileManager.default.createDirectory(at: custom, withIntermediateDirectories: true)
            defaults.set(["codex": custom.path], forKey: DefaultsKey.notchAgentsLogRoots)
            let configured = AgentLogRoot.all(home: root, defaults: defaults)
            suite.expect(configured.filter { $0.provider == .codex }.map(\.url.path) == [AgentLogRoot.canonical(custom).path]
                         && configured.contains { $0.provider == .claude && $0.url.path.hasSuffix(".claude/projects") },
                         "one source directory override replaces default roots without changing other providers")
            suite.expect(!SettingsBackupSupport.exportKeys().contains(DefaultsKey.notchAgentsLogRoots),
                         "all local log directory overrides are excluded from portable backups")
            let log = custom.appendingPathComponent("test.jsonl")
            try Data().write(to: log)
            let cursor = AgentLogCursor(path: log.path, provider: .codex)
            AgentLogReader.readAppended(cursor) { _ in }
            suite.expect(cursor.readHealth == .ready && cursor.readAt != nil,
                         "an actual successful empty file read is distinct from unreadable data")
            try FileManager.default.removeItem(at: log)
            AgentLogReader.readAppended(cursor) { _ in }
            suite.expect(cursor.readHealth == .unreadable,
                         "the real accounting reader reports file access failure instead of prior success")
            for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
            defaults.set(true, forKey: DefaultsKey.notchEnabled)
            defaults.set(true, forKey: DefaultsKey.notchAgentsEnabled)
            service.synchronize()
            pump { service.snapshot.statuses.contains { $0.id == "codex" } }
            suite.expect(service.snapshot.statuses.first { $0.id == "codex" }?.health == .checking,
                         "directory existence alone does not publish successful usage availability")
            let config = AgentLogRoot.configuration(in: defaults)
            let stamp = Date()
            var report = AgentConnectionStatus(id: "codex", health: .ready, checkedAt: stamp, updatedAt: stamp, records: 1)
            report.observedCapabilities = [.logs, .usage]
            service.noteLocalRead(report, sourceConfiguration: config)
            suite.expect(service.snapshot.statuses.first { $0.id == "codex" }?.observedCapabilities == [.logs, .usage],
                         "capability availability comes from accounting-reader evidence")
            service.noteLocalRead(AgentConnectionStatus(id: "codex", health: .unreadable), sourceConfiguration: config)
            suite.expect(service.snapshot.statuses.first { $0.id == "codex" }?.health == .unreadable
                         && service.snapshot.statuses.first { $0.id == "codex" }?.updatedAt == stamp,
                         "a native read failure retains last success time and exposes the current error")
            defaults.set(["codex": root.appendingPathComponent("missing").path], forKey: DefaultsKey.notchAgentsLogRoots)
            service.synchronize()
            service.noteLocalRead(report, sourceConfiguration: config)
            pump { service.snapshot.statuses.contains { $0.id == "codex" && $0.health == .notFound } }
            suite.expect(service.snapshot.statuses.first { $0.id == "codex" }?.health == .notFound,
                         "a changed directory rejects telemetry from the previous source configuration")
        } catch { suite.expect(false, "phase A directory and diagnostic fixtures: \(error)") }
        incrementalGemini(suite)
        sessionProjection(suite)
    }

    private static func incrementalGemini(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vorss-incremental-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            let chats = root.appendingPathComponent("tmp/h/chats")
            try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
            let file = chats.appendingPathComponent("session-live.jsonl")
            let header = "{\"sessionId\":\"live\"}\n"
            let message = "{\"id\":\"r\",\"type\":\"gemini\",\"timestamp\":\"\(stamp)\",\"tokens\":{\"input\":100}}\n"
            let first = Data((header + message).utf8)
            try first.write(to: file)
            let scanner = GeminiReader.Scanner(), now = AgentTimestamp.parse(stamp)!
            _ = scanner.read(root: root, now: now)
            let patch = Data("{\"$patch\":{\"id\":\"r\",\"tokens\":{\"input\":70}}}\n".utf8)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: patch); try handle.close()
            let revised = scanner.read(root: root, now: now)
            suite.expect(revised.records.count == 1 && revised.records.first?.tokens.input == 70 && scanner.decodedBytes == patch.count,
                         "Gemini append decodes only the appended batch and applies downward revisions once")
            let cold = GeminiReader.Scanner().read(root: root, now: now)
            suite.expect(cold.records == revised.records, "incremental and cold Gemini replay produce identical native identities/counters")
            _ = scanner.read(root: root, now: now)
            suite.expect(scanner.decodedBytes == 0, "an unchanged Gemini stream is not decoded again")
            try Data((header + message.replacingOccurrences(of: "100", with: "250") + String(decoding: patch, as: UTF8.self)).utf8).write(to: file, options: .atomic)
            suite.expect(scanner.read(root: root, now: now).records.first?.tokens.input == 70 && scanner.decodedBytes > patch.count,
                         "a replaced Gemini stream replays rather than reusing the previous cursor")
            try Data(header.utf8).write(to: file)
            suite.expect(scanner.read(root: root, now: now).records.isEmpty,
                         "truncating a Gemini stream removes the previous response contribution")
            try first.write(to: file)
            _ = scanner.read(root: root, now: now)
            try Data((header + "invalid committed line\n").utf8).write(to: file)
            let failed = scanner.read(root: root, now: now)
            suite.expect(failed.status.health == .unreadable && failed.records.first?.tokens.input == 100,
                         "a failed stream batch does not corrupt the last successful decoder state")
            try first.write(to: file, options: .atomic)
            suite.expect(scanner.read(root: root, now: now).records.count == 1,
                         "repair after a failed batch has neither lost nor duplicated responses")
        } catch { suite.expect(false, "incremental Gemini fixture: \(error)") }
    }

    private static func sessionProjection(_ suite: TestSuite) {
        let now = Date()
        let a = AgentUsageRecord(provider: .codex, date: now, model: "model-a", project: "project", session: "native",
            tokens: AgentTokens(input: 10), cost: 0.1, savings: 0)
        let b = AgentUsageRecord(provider: .codex, date: now, model: "model-b", project: "project", session: "native",
            tokens: AgentTokens(input: 20), cost: 0.2, savings: 0, reportedCost: true)
        let missing = AgentUsageRecord(provider: .gemini, date: now, model: "", project: "", session: "gemini",
            tokens: AgentTokens(output: 3), cost: nil, savings: 0)
        let turn = AgentLiveSession(id: "source", provider: .codex, started: now, lastActivity: now, model: "model-b", project: "project", tokens: AgentTokens(input: 999), cost: 100)
        let rows = AgentSessionSummary.build(records: [a, b, missing], sources: [["source"], ["source"], []], live: [turn], providers: [.codex, .gemini], now: now)
        let codex = rows.first { $0.provider == .codex }
        suite.expect(rows.count == 2 && codex?.tokens.total == 30 && codex?.models == ["model-a", "model-b"] && codex?.running == true,
                     "session projection groups native identity and matches a running source without adding live counters twice")
        suite.expect(codex?.costKind == .mixed && rows.first { $0.provider == .gemini }?.costKind == .unknown
                     && rows.first { $0.provider == .gemini }?.running == false,
                     "reported/estimated/unpriced costs stay distinct and usage-only Gemini has no manufactured task state")
        suite.expect(AgentSessionSummary.build(records: [a, missing], sources: [], live: [], providers: [.gemini], now: now, limit: 1).count == 1,
                     "session lists obey provider switches and bound displayed rows")
    }

}
