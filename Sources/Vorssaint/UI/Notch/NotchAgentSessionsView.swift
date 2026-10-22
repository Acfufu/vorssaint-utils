// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

enum AgentSessionSelection: Identifiable {
    case local(AgentSessionSummary)
    case gateway(MagpieUsageReading.Request, Int, Date?, AgentConnectionHealth)
    var id: String {
        switch self {
        case .local(let row): return "local:" + row.id
        case .gateway(_, let index, _, _): return "gateway:\(index)"
        }
    }
}

struct NotchAgentSessionsView: View {
    let sessions: [AgentSessionSummary]
    let gateway: MagpieUsageReading?
    @ObservedObject private var l10n = L10n.shared
    @State private var selection: AgentSessionSelection?
    private var text: AgentConnectionStrings { AgentConnectionStrings(language: l10n.language) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(text[.localPrimary]).font(.caption).foregroundStyle(.secondary)
                Text(text[.local]).font(.headline)
                if sessions.isEmpty { Text(text[.noData]).font(.caption).foregroundStyle(.secondary) }
                ForEach(sessions) { row in
                    Button { selection = .local(row) } label: {
                        HStack(spacing: 10) {
                            NotchAgentMark(provider: row.provider, size: 16)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.provider.displayName + " · " + (row.project.isEmpty ? text[.notReported] : row.project))
                                    .lineLimit(2)
                                Text(row.running ? text[.running] : text[.notReported])
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Text(AgentFormat.tokens(row.tokens.total)).monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption)
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint(text[.details])
                    Divider()
                }
                if let gateway {
                    Text("magpie · " + text[.requests]).font(.headline)
                    Text(text[.separate]).font(.caption).foregroundStyle(.secondary)
                    if gateway.requestsHealth != .ready {
                        Text(text.status(gateway.requestsHealth)).font(.caption).foregroundStyle(.orange)
                    }
                    if let date = gateway.requestsUpdatedAt {
                        HStack { Text(text[.lastRead]); Text(date, style: .relative) }
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if gateway.requests.isEmpty { Text(text[.noData]).font(.caption).foregroundStyle(.secondary) }
                    ForEach(Array(gateway.requests.enumerated()), id: \.offset) { index, row in
                        Button { selection = .gateway(row, index, gateway.requestsUpdatedAt, gateway.requestsHealth) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(row.agent.isEmpty ? text[.notReported] : row.agent).lineLimit(1)
                                    Text(row.source == "log" ? text[.local] : "magpie").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 4)
                                Text(AgentFormat.tokens(row.tokens) + " Token").monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHint(text[.details])
                        Divider()
                    }
                }
            }.padding(14)
        }
        .sheet(item: $selection) { AgentSessionDetailView(selection: $0) }
        .onChange(of: sessions) { _, rows in
            if case .local(let previous) = selection {
                selection = rows.first(where: { $0.id == previous.id }).map(AgentSessionSelection.local)
            }
        }
    }
}

struct AgentSessionDetailView: View {
    let selection: AgentSessionSelection
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared
    private var text: AgentConnectionStrings { AgentConnectionStrings(language: l10n.language) }
    private var agents: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(text[.details]).font(.headline)
                Spacer()
                Button(text[.done]) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch selection {
                    case .local(let row):
                        field(agents.agents, row.provider.displayName)
                        field(text[.project], row.project)
                        field(text[.model], row.models.sorted().joined(separator: " / "))
                        field(text[.provider], "")
                        field(text[.account], "")
                        field(text[.status], row.running ? text[.running] : text[.notReported])
                        field("Token", AgentFormat.tokens(row.tokens.total))
                        field(text[.cost], localCost(row))
                        field(text[.local], row.provider.displayName)
                        dateField(row.updatedAt)
                    case .gateway(let row, _, let updatedAt, let health):
                        field(agents.agents, row.agent)
                        field(text[.project], "")
                        field(text[.model], row.model)
                        field(text[.provider], row.knownProvider ?? "")
                        field(text[.account], "")
                        field(text[.status], text[.notReported])
                        field("Token", AgentFormat.tokens(row.tokens))
                        field(text[.cost], row.priced != false ? row.cost.map { "magpie · " + text[.reportedCost] + " · " + AgentFormat.cost($0) } ?? text[.notReported] : text[.unpriced])
                        field(text[.readOnly], row.source == "log" ? "magpie · " + text[.local] : "magpie")
                        dateField(row.date)
                        if health != .ready { field(text[.status], text.status(health)) }
                        if let updatedAt {
                            field(text[.lastRead], updatedAt.formatted(date: .abbreviated, time: .shortened))
                        }
                        Text(text[.separate]).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }.padding(20).frame(minWidth: 320, idealWidth: 440, maxWidth: 520, minHeight: 400, idealHeight: 580)
            .environment(\.locale, l10n.language.formattingLocale())
    }

    private func field(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value.isEmpty ? text[.notReported] : value).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
        }
    }
    private func dateField(_ date: Date) -> some View {
        field(text[.eventTime], date.formatted(date: .abbreviated, time: .shortened))
    }
    private func localCost(_ row: AgentSessionSummary) -> String {
        if row.costKind == .unknown { return text[.unpriced] }
        let kind: String
        switch row.costKind {
        case .estimate: kind = agents.apiValue + " · " + agents.estimated
        case .reported: kind = text[.reportedCost]
        case .mixed: kind = text[.mixedCost]
        case .unknown: kind = text[.unpriced]
        }
        return kind + " · " + (row.unpriced > 0 ? "≥ " : "") + AgentFormat.cost(row.cost)
    }
}
