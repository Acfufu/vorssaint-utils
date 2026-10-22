// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if VORSSAINT_DEVELOPMENT
import Foundation

/// Explicit Developer inspection, not another background accounting engine.
/// Exercises the production reader on one newest file per enabled source.
enum AgentSourceInspection {
    struct Result {
        let statuses: [AgentConnectionStatus]
        let sessions: [AgentSessionSummary]
    }
    static func read(home: URL, defaults: UserDefaults) -> Result {
        let providers = Set(NotchAgentSupport.providers(in: defaults)).subtracting([.gemini])
        let roots = AgentLogRoot.all(home: home, defaults: defaults).filter { providers.contains($0.provider) }
        let files = AgentLogReader.discover(roots, since: Date().addingTimeInterval(-AgentUsageService.horizon))
        let store = AgentUsageStore()
        var statuses: [AgentConnectionStatus] = []
        let deadline = Date().addingTimeInterval(25)
        for provider in providers.sorted(by: { $0.rawValue < $1.rawValue }) {
            let candidates = roots.filter { $0.provider == provider }
            guard let file = files.last(where: { $0.provider == provider }) else {
                var status = AgentLogRoot.diagnostic(provider: provider, roots: candidates)
                if status.health == .checking { status.health = .noData }
                statuses.append(status)
                continue
            }
            let cursor = AgentLogCursor(path: file.path, provider: provider)
            var count = 0
            AgentLogReader.readAppended(cursor, since: Date().addingTimeInterval(-AgentUsageService.horizon),
                shouldContinue: { Date() < deadline }) { line in
                let entries = provider.reader.parse(line, state: &cursor.state, now: Date())
                count += entries.filter { if case .usage = $0 { return true }; return false }.count
                _ = store.apply(entries, file: file.path, provider: provider, tracksTurns: false, modified: cursor.modified)
            }
            let health: AgentConnectionHealth = cursor.readHealth == .unreadable ? .unreadable : Date() >= deadline ? .partial : count > 0 ? .ready : .noData
            var status = AgentConnectionStatus(id: provider.rawValue, health: health, checkedAt: Date(), updatedAt: cursor.readAt, records: count)
            if health == .ready || health == .noData || (health == .partial && cursor.readAt != nil) {
                status.observedCapabilities.insert(.logs)
                if count > 0 { status.observedCapabilities.insert(.usage) }
                if store.limits[provider] != nil { status.observedCapabilities.insert(.allowance) }
            }
            statuses.append(status)
        }
        return Result(statuses: statuses, sessions: store.snapshot(plans: [:], providers: providers, now: Date()).sessions)
    }
}
#endif
