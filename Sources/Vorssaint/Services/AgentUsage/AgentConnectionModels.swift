// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum AgentConnectionHealth: String, Equatable {
    case disabled, notFound, noData, ready, checking, unreadable, invalid, offline, unauthorized, stale
}

struct AgentConnectionStatus: Equatable, Identifiable {
    let id: String
    var health: AgentConnectionHealth
    var location: String = ""
    var checkedAt: Date?
    var updatedAt: Date?
    var records = 0
}

/// Gateway data has its own scope. It can include local history already counted
/// by the native readers, so it is never added to the native usage totals.
struct MagpieUsageReading: Equatable {
    struct Totals: Decodable, Equatable {
        let calls: Int
        let input: Int
        let output: Int
        let cacheRead: Int
        let cacheWrite: Int
        let cost: Double
        let unpriced: Int
        var tokens: Int { input + output + cacheRead + cacheWrite }
        enum CodingKeys: String, CodingKey {
            case calls, input, output, cost, unpriced
            case cacheRead = "cache_read", cacheWrite = "cache_write"
        }
    }
    struct Request: Decodable, Equatable, Identifiable {
        let date: Date
        let agent: String
        let provider: String
        let model: String
        let session: String?
        let input: Int
        let output: Int
        let cacheRead: Int
        let cacheWrite: Int
        let cost: Double?
        let priced: Bool?
        let source: String?
        var id: String { "\(date.timeIntervalSince1970):\(agent):\(session ?? ""):\(model):\(input):\(output)" }
        var tokens: Int { input + output + cacheRead + cacheWrite }
        enum CodingKeys: String, CodingKey {
            case agent, provider, model, session, cost, priced, source
            case date = "t", input = "in", output = "out"
            case cacheRead = "cache_read", cacheWrite = "cache_write"
        }
    }
    struct Window: Decodable, Equatable {
        let name: String
        let used: Double
        let remaining: Double
        let resetsAt: Date?
        let unlimited: Bool?
    }
    struct Quota: Decodable, Equatable, Identifiable {
        let provider: String
        let name: String
        let kind: String
        let windows: [Window]
        let hasError: Bool
        let readAt: Date?
        let asOf: Date?
        // Account identities stay in the gateway. Retain a local array position
        // for stable differentiation without copying login addresses to disk.
        var index = 0
        var id: String { "\(provider):\(kind):\(index)" }
        enum CodingKeys: String, CodingKey { case provider, name, kind, windows, error, readAt, asOf }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            provider = try c.decode(String.self, forKey: .provider)
            name = try c.decode(String.self, forKey: .name)
            kind = try c.decode(String.self, forKey: .kind)
            windows = try c.decodeIfPresent([Window].self, forKey: .windows) ?? []
            hasError = !(try c.decodeIfPresent(String.self, forKey: .error) ?? "").isEmpty
            readAt = try c.decodeIfPresent(Date.self, forKey: .readAt)
            asOf = try c.decodeIfPresent(Date.self, forKey: .asOf)
        }
    }
    let totals: Totals?
    let requests: [Request]
    let requestCount: Int?
    let quotas: [Quota]
    let checkedAt: Date
    let summaryHealth: AgentConnectionHealth
    let requestsHealth: AgentConnectionHealth
    let quotasHealth: AgentConnectionHealth
}

struct AgentConnectionsSnapshot: Equatable {
    var statuses: [AgentConnectionStatus] = []
    var gemini: [AgentUsageRecord] = []
    var magpie: MagpieUsageReading?
}
