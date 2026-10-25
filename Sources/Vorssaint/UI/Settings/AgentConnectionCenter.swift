// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct AgentConnectionCenter: View {
    @ObservedObject private var connections: AgentConnectionsService
    private let defaults: UserDefaults
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchAgentsMagpie) private var magpie = false
    @AppStorage(DefaultsKey.notchAgentsMagpiePort) private var port = "3425"
    @AppStorage(DefaultsKey.notchAgentsGeminiRoot) private var geminiRoot = ""
    @State private var preferenceRevision = 0
    var compact = false
    private var text: AgentConnectionStrings { AgentConnectionStrings(language: l10n.language) }
    private var agents: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }

    init(connections: AgentConnectionsService = .shared, defaults: UserDefaults = .standard, compact: Bool = false) {
        self.connections = connections
        self.defaults = defaults
        self.compact = compact
        _magpie = AppStorage(wrappedValue: false, DefaultsKey.notchAgentsMagpie, store: defaults)
        _port = AppStorage(wrappedValue: "3425", DefaultsKey.notchAgentsMagpiePort, store: defaults)
        _geminiRoot = AppStorage(wrappedValue: "", DefaultsKey.notchAgentsGeminiRoot, store: defaults)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(text[.title], systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.headline)
                Spacer()
                Button(text[.refresh]) { connections.synchronize(); connections.refresh(force: true) }
                    .disabled(!NotchAgentSupport.isEnabled(in: defaults))
            }
            ForEach(AgentProvider.allCases) { provider in providerRow(provider) }
            Divider()
            HStack {
                Label("magpie", systemImage: "network")
                Spacer()
                Text(text[.readOnly]).font(.caption).foregroundStyle(.secondary)
                Toggle("magpie", isOn: $magpie).labelsHidden().toggleStyle(.switch)
            }
            if magpie {
                HStack {
                    Text("127.0.0.1")
                    TextField(text[.port], text: $port)
                        .textFieldStyle(.roundedBorder).frame(width: 76)
                        .accessibilityLabel(text[.port])
                    statusView(connections.snapshot.statuses.first { $0.id == "magpie" })
                    Spacer(minLength: 0)
                }
                if let reading = connections.snapshot.magpie {
                    MagpieUsageDetails(reading: reading, compact: compact)
                }
            }
            Text(text[.localPrimary]).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { connections.synchronize() }
        .onChange(of: magpie) { _, _ in synchronize() }
        .onChange(of: port) { _, _ in synchronize() }
        .onChange(of: geminiRoot) { _, _ in synchronize() }
    }

    private func synchronize() {
        if connections === AgentConnectionsService.shared { NotchService.shared.syncWithPreferences() }
        else { connections.synchronize(); connections.refresh(force: true) }
        preferenceRevision += 1
    }

    private func providerRow(_ provider: AgentProvider) -> some View {
        let enabled = defaults.object(forKey: NotchAgentSupport.key(for: provider)) as? Bool ?? true
        let status = connections.snapshot.statuses.first { $0.id == provider.rawValue }
        return VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top, spacing: 10) {
            NotchAgentMark(provider: provider, size: 15).frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(provider.displayName)
                    if let status, enabled { statusView(status) }
                }
                Text(provider == .gemini ? text[.usageOnly] : text[.local])
                    .font(.caption).foregroundStyle(.secondary)
                if enabled, let status, !status.location.isEmpty {
                    Text((status.location as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).help(status.location)
                }
            }
            Spacer(minLength: 8)
            Toggle(provider.displayName, isOn: Binding(get: {
                _ = preferenceRevision
                return defaults.object(forKey: NotchAgentSupport.key(for: provider)) as? Bool ?? true
            }, set: { value in
                defaults.set(value, forKey: NotchAgentSupport.key(for: provider))
                synchronize()
            })).labelsHidden().toggleStyle(.switch)
        }
        HStack {
            Button(provider == .gemini ? text[.chooseFolder] : text[.chooseLogFolder]) { chooseFolder(provider) }
            if hasCustomFolder(provider) {
                Button(text[.defaultLogFolder]) { setFolder(nil, provider: provider) }
            }
        }.font(.caption)
        DisclosureGroup(text[.capabilities]) {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(AgentCapability.allCases) { capability in
                    let supported = AgentAdapterDescriptor.descriptor(for: provider).capabilities.contains(capability)
                    HStack(alignment: .firstTextBaseline) {
                        Text(text.capability(capability))
                        Spacer(minLength: 8)
                        Text(supported ? text[.supported] + " · " + (status?.observedCapabilities.contains(capability) == true
                            ? text[.ready] : text[.notReported]) : text[.unsupported])
                            .foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                    }.font(.caption)
                }
            }.padding(.top, 6)
        }.font(.caption)
        Divider()
        }
    }

    private func hasCustomFolder(_ provider: AgentProvider) -> Bool {
        if provider == .gemini { return !geminiRoot.isEmpty }
        return (defaults.dictionary(forKey: DefaultsKey.notchAgentsLogRoots) as? [String: String])?[provider.rawValue] != nil
    }

    private func setFolder(_ path: String?, provider: AgentProvider) {
        if provider == .gemini { geminiRoot = path ?? "" }
        else {
            var roots = defaults.dictionary(forKey: DefaultsKey.notchAgentsLogRoots) as? [String: String] ?? [:]
            roots[provider.rawValue] = path
            defaults.set(roots, forKey: DefaultsKey.notchAgentsLogRoots)
            synchronize()
        }
    }

    private func statusView(_ value: AgentConnectionStatus?) -> some View {
        let health = value?.health ?? .disabled
        return VStack(alignment: .leading, spacing: 2) {
            Text(text.status(health)).font(.caption)
                .foregroundStyle([.ready, .disabled, .notFound, .noData].contains(health) ? Color.secondary : Color.orange)
            if let date = value?.updatedAt {
                Text(date, style: .relative).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func chooseFolder(_ provider: AgentProvider) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = provider == .gemini ? text[.chooseFolder] : text[.chooseLogFolder]
        if let location = connections.snapshot.statuses.first(where: { $0.id == provider.rawValue })?.location {
            panel.directoryURL = URL(fileURLWithPath: location, isDirectory: true)
        }
        if panel.runModal() == .OK, let url = panel.url { setFolder(url.path, provider: provider) }
    }
}

struct MagpieUsageDetails: View {
    let reading: MagpieUsageReading
    var compact = false
    @ObservedObject private var l10n = L10n.shared
    private var text: AgentConnectionStrings { AgentConnectionStrings(language: l10n.language) }
    private var agents: NotchAgentStrings { FeatureStrings.notchAgents(l10n.language) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            details(now: context.date)
        }
    }

    private func details(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let totals = reading.totals {
                HStack(spacing: 18) {
                    VStack(alignment: .leading) {
                        Text((reading.summaryUpdatedAt.map { Calendar.current.isDate($0, inSameDayAs: now) } == true ? agents.today : text[.lastRead]) + " · Token").font(.caption).foregroundStyle(.secondary)
                        Text(AgentFormat.tokens(totals.tokens)).font(.title3.monospacedDigit())
                    }
                    VStack(alignment: .leading) {
                        Text(text[.reportedCost]).font(.caption).foregroundStyle(.secondary)
                        Text((totals.unpriced > 0 ? "≥ " : "") + AgentFormat.cost(totals.cost))
                            .font(.title3.monospacedDigit())
                    }
                }
            }
            endpointStatus(reading.summaryHealth, updatedAt: reading.summaryUpdatedAt, now: now)
            if !compact {
                Divider()
                Text(text[.requests]).font(.subheadline.weight(.medium))
                endpointStatus(reading.requestsHealth, updatedAt: reading.requestsUpdatedAt, now: now)
                if reading.requestsHealth == .ready && reading.requests.isEmpty {
                    Text(text[.noData]).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(reading.requests.prefix(20).enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(row.agent).fontWeight(.medium)
                            Spacer()
                            Text(AgentFormat.tokens(row.tokens) + " Token").monospacedDigit()
                        }
                        Text([row.knownProvider ?? text[.notReported], row.model].filter { !$0.isEmpty }.joined(separator: " / "))
                            .foregroundStyle(.secondary).lineLimit(2)
                        Text(row.source == "log" ? text[.local] : (row.source.flatMap { $0.isEmpty ? nil : $0 } ?? "magpie"))
                            .foregroundStyle(.secondary)
                        Text(row.date, style: .relative).foregroundStyle(.secondary)
                    }.font(.caption)
                    Divider()
                }
                Text(text[.quotas]).font(.subheadline.weight(.medium))
                endpointStatus(reading.quotasHealth, updatedAt: reading.quotasUpdatedAt, now: now)
                if reading.quotasHealth == .ready && reading.quotas.isEmpty {
                    Text(text[.noLimits]).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(reading.quotas) { quota in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(quota.name + " · \(quota.index + 1)").font(.caption.weight(.medium))
                        if quota.hasError {
                            Text(text[.unreadable]).font(.caption).foregroundStyle(.orange)
                        }
                        if quota.windows.isEmpty { Text(text[.noLimits]).font(.caption).foregroundStyle(.secondary) }
                        ForEach(Array(quota.windows.enumerated()), id: \.offset) { _, window in
                            HStack {
                                Text(window.name)
                                Spacer()
                                Text(window.unlimited == true ? "∞" : AgentFormat.percent(window.remaining / 100))
                            }.font(.caption)
                            if let date = window.resetsAt {
                                Text(text[.resetsAt] + " · " + date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        if let date = quota.readAt ?? quota.asOf {
                            HStack {
                                if now.timeIntervalSince(date) > 600 { Text(text[.stale]) }
                                Text(date, style: .relative)
                            }.font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func endpointStatus(_ health: AgentConnectionHealth, updatedAt: Date?, now: Date) -> some View {
        let display = MagpieUsageReading.displayHealth(health, updatedAt: updatedAt, now: now)
        return VStack(alignment: .leading, spacing: 2) {
            if display != .ready {
                Text(text.status(display)).foregroundStyle(.orange)
            }
            if let date = updatedAt {
                HStack {
                    Text(display == .ready || display == .stale ? text[.lastRead] : text[.stale])
                    if !Calendar.current.isDate(date, inSameDayAs: now) { Text(date, style: .date) }
                    Text(date, style: .relative)
                }.foregroundStyle(.secondary)
            }
        }.font(.caption)
    }
}

struct AgentConnectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared
    var body: some View {
        VStack(spacing: 0) {
            ScrollView { AgentConnectionCenter().padding(22) }
            Divider()
            HStack {
                Spacer()
                Button(AgentConnectionStrings(language: l10n.language)[.done]) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }.padding(14)
        }
        .frame(width: 520, height: 650)
        .environment(\.locale, l10n.language.formattingLocale())
    }
}
