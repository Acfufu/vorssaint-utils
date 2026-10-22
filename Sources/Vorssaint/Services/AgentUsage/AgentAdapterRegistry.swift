// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum AgentCapability: String, CaseIterable, Identifiable {
    case logs, usage, taskEvents, allowance, openApplication
    var id: String { rawValue }
}

struct AgentAdapterDescriptor: Identifiable {
    let provider: AgentProvider
    let capabilities: Set<AgentCapability>
    var id: AgentProvider { provider }
    static let all: [Self] = AgentProvider.allCases.map { provider in
        var capabilities: Set<AgentCapability> = [.logs, .usage]
        if provider != .gemini { capabilities.insert(.taskEvents) }
        if provider.reportsLimits { capabilities.insert(.allowance) }
        return Self(provider: provider, capabilities: capabilities)
    }
    static func descriptor(for provider: AgentProvider) -> Self {
        all.first { $0.provider == provider }!
    }
}

extension AgentLogRoot {
    static func configuration(in defaults: UserDefaults) -> String {
        let roots = defaults.dictionary(forKey: DefaultsKey.notchAgentsLogRoots) as? [String: String] ?? [:]
        let bytes = (try? JSONSerialization.data(withJSONObject: roots, options: [.sortedKeys])) ?? Data()
        return bytes.base64EncodedString()
    }
}

extension AgentLogRoot {
    /// A directory listing is a discovery check, not proof of parsed usage.
    /// Inspect errors directly: permission denial must not look like absence.
    static func diagnostic(provider: AgentProvider, roots: [Self], now: Date = Date()) -> AgentConnectionStatus {
        let candidates = roots.filter { $0.provider == provider }
        var found: URL?
        var failure: (URL, AgentConnectionHealth)?
        for root in candidates {
            do {
                _ = try FileManager.default.contentsOfDirectory(at: root.url, includingPropertiesForKeys: nil)
                if found == nil { found = root.url }
            } catch {
                let error = error as NSError
                if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { continue }
                let denied = error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError
                failure = (root.url, denied ? .unauthorized : .unreadable)
            }
        }
        return AgentConnectionStatus(id: provider.rawValue, health: failure?.1 ?? (found == nil ? .notFound : .checking),
            location: (failure?.0 ?? found ?? candidates.first?.url)?.path ?? "", checkedAt: now)
    }
}
