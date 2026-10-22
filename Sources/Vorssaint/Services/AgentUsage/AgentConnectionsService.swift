// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Combine
import Foundation

/// Main-thread lifecycle and publication; filesystem work stays on its own
/// serial queue. A generation rejects late reads after disabling or changing
/// a source. Nothing writes another tool's files or starts an agent process.
final class AgentConnectionsService: ObservableObject {
    static let shared = AgentConnectionsService()
    @Published private(set) var snapshot = AgentConnectionsSnapshot()
    var onNativeRefresh: (() -> Void)?
    private var filesystemHealth: [AgentProvider: AgentConnectionHealth] = [:]
    private var nativeReadings: [AgentProvider: AgentConnectionStatus] = [:]
    var onGeminiChange: (([AgentUsageRecord]) -> Void)?
    private let queue = DispatchQueue(label: "com.vorssaint.agent-connections", qos: .utility)
    private let client = MagpieReadOnlyClient()
    private let gatewaySession: URLSession?
    private let defaults: UserDefaults
    private let home: URL
    private var scanner = GeminiReader.Scanner()
    private var timer: Timer?
    private var request: Task<Void, Never>?
    private var revision = 0
    private var active = false
    private var reading = false
    private var configuration = ""
    private var gatewayAttempt = Date.distantPast
    private var gatewayFailures = 0
    private final class ReadCancellation {
        private let lock = NSLock()
        private var cancelled = false
        var isCancelled: Bool { lock.withLock { cancelled } }
        func cancel() { lock.withLock { cancelled = true } }
    }
    private var readCancellation = ReadCancellation()

    init(defaults: UserDefaults = .standard, home: URL = FileManager.default.homeDirectoryForCurrentUser,
         gatewaySession: URLSession? = nil) {
        self.gatewaySession = gatewaySession
        self.defaults = defaults
        self.home = home
    }

    func synchronize() {
        guard NotchAgentSupport.isEnabled(in: defaults) else { stop(); return }
        let config = NotchAgentSupport.providers(in: defaults).map(\.rawValue).joined(separator: ",")
            + "|" + AgentLogRoot.configuration(in: defaults)
            + "|" + (defaults.string(forKey: DefaultsKey.notchAgentsGeminiRoot) ?? "")
            + "|\(defaults.bool(forKey: DefaultsKey.notchAgentsMagpie))|"
            + (defaults.string(forKey: DefaultsKey.notchAgentsMagpiePort) ?? "3425")
        if config != configuration { stop(); configuration = config }
        guard !active else { return }
        active = true
        refresh()
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        readCancellation.cancel()
        revision += 1
        active = false
        timer?.invalidate()
        timer = nil
        request?.cancel()
        request = nil
        reading = false
        gatewayFailures = 0
        gatewayAttempt = .distantPast
        configuration = ""
        filesystemHealth.removeAll()
        nativeReadings.removeAll()
        snapshot = AgentConnectionsSnapshot()
        onGeminiChange?([])
        queue.async { [self] in scanner = GeminiReader.Scanner() }
    }

    func pause() {
        readCancellation.cancel()
        revision += 1
        active = false
        reading = false
        timer?.invalidate()
        timer = nil
        request?.cancel()
        request = nil
        gatewayAttempt = .distantPast
    }

    func refresh(force: Bool = false) {
        guard active else { return }
        if force { onNativeRefresh?() }
        let version = revision
        if !reading {
            reading = true
            let cancellation = ReadCancellation()
            readCancellation = cancellation
            let providers = Set(NotchAgentSupport.providers(in: defaults))
            let customRoot = defaults.string(forKey: DefaultsKey.notchAgentsGeminiRoot) ?? ""
            let root = customRoot.isEmpty ? home.appendingPathComponent(".gemini")
                : URL(fileURLWithPath: customRoot, isDirectory: true)
            queue.async { [self] in
                guard !cancellation.isCancelled else { return }
                let now = Date()
                let roots = AgentLogRoot.all(home: home, defaults: defaults)
                var statuses: [AgentConnectionStatus] = AgentProvider.allCases.filter { $0 != .gemini }.map { provider in
                    guard providers.contains(provider) else { return AgentConnectionStatus(id: provider.rawValue, health: .disabled) }
                    return AgentLogRoot.diagnostic(provider: provider, roots: roots, now: now)
                }
                let gemini = providers.contains(.gemini) ? scanner.read(root: root, now: now, shouldContinue: { !cancellation.isCancelled })
                    : (records: [AgentUsageRecord](), status: AgentConnectionStatus(id: "gemini", health: .disabled))
                statuses.append(gemini.status)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.active, self.revision == version else { return }
                    self.reading = false
                    self.snapshot.statuses = statuses.map { value in
                        guard let provider = AgentProvider(rawValue: value.id), provider != .gemini else { return value }
                        self.filesystemHealth[provider] = value.health
                        guard value.health == .checking,
                              let report = self.nativeReadings[provider] else { return value }
                        var result = report
                        result.location = value.location
                        return result
                    } + self.snapshot.statuses.filter { $0.id == "magpie" }
                    if self.snapshot.gemini != gemini.records {
                        self.snapshot.gemini = gemini.records
                        self.onGeminiChange?(gemini.records)
                    }
                }
            }
        }
        refreshGateway(force: force)
    }

    /// Results emitted by the same reader that supplies accounting. A changed
    /// root configuration or stopped generation cannot publish old diagnostics.
    func noteLocalRead(_ value: AgentConnectionStatus, sourceConfiguration: String) {
        guard active, sourceConfiguration == AgentLogRoot.configuration(in: defaults),
              let provider = AgentProvider(rawValue: value.id),
              NotchAgentSupport.providers(in: defaults).contains(provider), provider != .gemini else { return }
        var report = value
        if report.updatedAt == nil || report.health == .unreadable || report.health == .unauthorized {
            report.updatedAt = nativeReadings[provider]?.updatedAt
        }
        nativeReadings[provider] = report
        if let index = snapshot.statuses.firstIndex(where: { $0.id == value.id }),
           filesystemHealth[provider] == .checking {
            report.location = snapshot.statuses[index].location
            snapshot.statuses[index] = report
        }
    }

    private func refreshGateway(force: Bool) {
        guard defaults.bool(forKey: DefaultsKey.notchAgentsMagpie) else {
            setGateway(AgentConnectionStatus(id: "magpie", health: .disabled))
            return
        }
        guard request == nil else { return }
        let delay = min(300.0, 30 * pow(2, Double(min(4, gatewayFailures))))
        guard force || Date().timeIntervalSince(gatewayAttempt) >= delay else { return }
        let port = defaults.string(forKey: DefaultsKey.notchAgentsMagpiePort) ?? "3425"
        guard let endpoint = MagpieReadOnlyClient.endpoint(port: port) else {
            setGateway(AgentConnectionStatus(id: "magpie", health: .invalid)); return
        }
        gatewayAttempt = Date()
        let version = revision
        setGateway(AgentConnectionStatus(id: "magpie", health: .checking, location: endpoint.absoluteString,
            checkedAt: gatewayAttempt, updatedAt: snapshot.magpie?.summaryUpdatedAt))
        request = Task { @MainActor [weak self, client, gatewaySession] in
            let reading = await client.read(base: endpoint, using: gatewaySession)
            guard !Task.isCancelled else { return }
            do {
                guard let self, self.active, self.revision == version else { return }
                self.request = nil
                let health = reading.health
                self.gatewayFailures = reading.allEndpointsReady ? 0 : self.gatewayFailures + 1
                self.snapshot.magpie = reading.retainingSuccessfulData(from: self.snapshot.magpie)
                self.setGateway(AgentConnectionStatus(id: "magpie", health: health,
                    location: endpoint.absoluteString, checkedAt: reading.checkedAt,
                    updatedAt: self.snapshot.magpie?.summaryUpdatedAt, records: self.snapshot.magpie?.requests.count ?? 0))
            }
        }
    }

    private func setGateway(_ value: AgentConnectionStatus) {
        snapshot.statuses.removeAll { $0.id == "magpie" }
        snapshot.statuses.append(value)
    }
}
