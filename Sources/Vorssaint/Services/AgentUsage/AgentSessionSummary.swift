// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// A local session projection. Gateway ledger rows never enter this aggregate.
/// A native source-file relationship, not model/time similarity, links a turn.
struct AgentSessionSummary: Equatable, Identifiable {
    enum CostKind { case estimate, reported, mixed, unknown }
    let id: String
    let provider: AgentProvider
    var project: String
    var models: Set<String> = []
    var tokens = AgentTokens()
    var cost = 0.0
    var unpriced = 0
    var hasReported = false
    var hasEstimate = false
    var updatedAt: Date
    var running = false
    var costKind: CostKind {
        if hasReported && hasEstimate { return .mixed }
        if hasReported { return .reported }
        return hasEstimate ? .estimate : .unknown
    }

    static func build(records: [AgentUsageRecord], sources: [[String]], live: [AgentLiveSession],
                      providers: Set<AgentProvider>, now: Date, limit: Int = 100) -> [Self] {
        var groups: [String: Self] = [:]
        var matchedTurns = Set<String>()
        let turns = Set(live.map(\.id))
        let horizon = now.addingTimeInterval(-91 * 86_400)
        for (index, record) in records.enumerated() where providers.contains(record.provider) && record.date >= horizon && record.date <= now {
            // Missing session IDs remain explicitly unknown, not invented IDs
            // claiming to be a native session or an account.
            let identity = record.session.isEmpty ? "record:\(record.sourceID.isEmpty ? String(index) : record.sourceID)" : record.session
            let key = record.provider.rawValue + ":" + identity
            var row = groups[key] ?? Self(id: key, provider: record.provider, project: record.project, updatedAt: record.date)
            if record.date >= row.updatedAt && !record.project.isEmpty { row.project = record.project }
            row.updatedAt = max(row.updatedAt, record.date)
            if !record.model.isEmpty { row.models.insert(record.model) }
            row.tokens += record.tokens
            if let cost = record.cost {
                row.cost += cost
                if record.reportedCost { row.hasReported = true } else { row.hasEstimate = true }
            } else { row.unpriced += 1 }
            if sources.indices.contains(index) {
                let matches = Set(sources[index]).intersection(turns)
                if !matches.isEmpty {
                    row.running = true
                    matchedTurns.formUnion(matches)
                    row.updatedAt = max(row.updatedAt, live.filter { matches.contains($0.id) }.map(\.lastActivity).max() ?? row.updatedAt)
                }
            }
            groups[key] = row
        }
        for turn in live where providers.contains(turn.provider) && !matchedTurns.contains(turn.id) {
            let key = "turn:" + turn.id
            var row = Self(id: key, provider: turn.provider, project: turn.project, updatedAt: turn.lastActivity, running: true)
            if !turn.model.isEmpty { row.models.insert(turn.model) }
            row.tokens = turn.tokens
            // A live turn's fallback numeric zero is not a reported cost.
            groups[key] = row
        }
        return Array(groups.values.sorted { $0.updatedAt == $1.updatedAt ? $0.id < $1.id : $0.updatedAt > $1.updatedAt }.prefix(max(0, limit)))
    }
}
