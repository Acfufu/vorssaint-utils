// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if VORSSAINT_DEVELOPMENT
import AppKit
import SwiftUI

/// Explicit Developer-only native inspection of the production connection
/// center. Uses real local sources, isolated preferences and cached GET APIs;
/// it never starts the normal app's hardware/permission-dependent services.
enum AgentConnectionsProbe {
    private final class Delegate: NSObject, NSApplicationDelegate {
        var onTerminate: (() -> Void)?
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
        func applicationWillTerminate(_ notification: Notification) { onTerminate?() }
    }
    static func runAndExit() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = Delegate()
        app.delegate = delegate
        let domain = "com.vorssaint.tests.agent-connections-preview.\(ProcessInfo.processInfo.processIdentifier)"
        let defaults = UserDefaults(suiteName: domain)!
        defaults.removePersistentDomain(forName: domain)
        defaults.register(defaults: Defaults.registeredDefaults)
        for feature in AppFeature.allCases { defaults.set(true, forKey: feature.availabilityKey) }
        defaults.set(true, forKey: DefaultsKey.notchEnabled)
        defaults.set(true, forKey: DefaultsKey.notchAgentsEnabled)
        defaults.set(CommandLine.arguments.contains("--with-magpie"), forKey: DefaultsKey.notchAgentsMagpie)
        let connections = AgentConnectionsService(defaults: defaults)
        delegate.onTerminate = { connections.stop(); defaults.removePersistentDomain(forName: domain) }
        let content = AgentConnectionCenter(connections: connections, defaults: defaults)
            .padding(24).frame(width: 540, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 760),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Vorssaint · AI Connections · Live local inspection"
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.documentView = host
        window.contentView = scroll
        host.setFrameSize(NSSize(width: 540, height: max(760, host.fittingSize.height)))
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        connections.synchronize()
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            let statuses = connections.snapshot.statuses
            if statuses.contains(where: { $0.id == "gemini" }),
               !defaults.bool(forKey: DefaultsKey.notchAgentsMagpie)
                || statuses.contains(where: { $0.id == "magpie" && $0.health != .checking }) { break }
        }
        host.setFrameSize(NSSize(width: 540, height: max(760, host.fittingSize.height)))
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        if let flag = CommandLine.arguments.firstIndex(of: "--capture-agent-connections"),
           CommandLine.arguments.indices.contains(flag + 1) {
            let folder = URL(fileURLWithPath: CommandLine.arguments[flag + 1], isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let visible = scroll.documentVisibleRect
                if let bitmap = host.bitmapImageRepForCachingDisplay(in: visible) {
                    host.effectiveAppearance.performAsCurrentDrawingAppearance {
                        host.cacheDisplay(in: visible, to: bitmap)
                    }
                    if let png = bitmap.representation(using: .png, properties: [:]) {
                        try png.write(to: folder.appendingPathComponent("connections-native.png"))
                    }
                }
                let gemini = connections.snapshot.statuses.first { $0.id == "gemini" }
                let gateway = connections.snapshot.magpie
                let card = NotchAgentGatewayCard(reading: gateway,
                    health: connections.snapshot.statuses.first { $0.id == "magpie" }?.health ?? .disabled,
                    onOpen: {})
                    .padding(14).frame(width: 500).foregroundStyle(.white)
                    .background(Color.black).preferredColorScheme(.dark)
                try capture(card, width: 500, height: 178,
                            to: folder.appendingPathComponent("island-gateway-native.png"))
                if CommandLine.arguments.contains("--capture-recovery-scenarios"), let gateway {
                    for (name, health, width) in [("offline", AgentConnectionHealth.offline, 360.0),
                                                  ("partial", .unauthorized, 390.0),
                                                  ("stale", .ready, 500.0),
                                                  ("offline-wide", .offline, 600.0)] {
                        let failed = MagpieUsageReading(totals: nil, requests: [], requestCount: nil, quotas: [],
                            checkedAt: Date(), summaryHealth: health,
                            requestsHealth: name == "partial" ? .ready : health, quotasHealth: health)
                        var scenario = failed.retainingSuccessfulData(from: gateway)
                        if name == "stale" {
                            scenario = gateway
                            scenario.summaryUpdatedAt = Date().addingTimeInterval(-86_400)
                        }
                        let view = VStack(alignment: .leading, spacing: 8) {
                            Text("SIMULATED · " + name + " · live counters retained")
                                .font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
                            NotchAgentGatewayCard(reading: scenario, health: scenario.health, onOpen: {})
                        }.padding(14).frame(width: width).foregroundStyle(.white)
                            .background(Color.black).preferredColorScheme(.dark)
                        try capture(view, width: width, height: 200,
                                    to: folder.appendingPathComponent("simulated-\(name)-native.png"))
                    }
                }
                // Explicit validation also decodes the oldest local JSON
                // document outside the UI's 91-day range. Its counters remain
                // separate and never enter the current usage snapshot.
                var historical: [AgentUsageRecord] = []
                let tmp = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/tmp")
                if let projects = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
                    for project in projects.prefix(128) {
                        let chats = project.appendingPathComponent("chats")
                        let files = (try? FileManager.default.contentsOfDirectory(at: chats, includingPropertiesForKeys: [.fileSizeKey])) ?? []
                        if let file = files.first(where: { $0.lastPathComponent.hasPrefix("session-") && $0.pathExtension == "json" }),
                           let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 32 << 20,
                           let data = try? Data(contentsOf: file),
                           let decoded = try? GeminiReader.records(data, jsonLines: false, since: .distantPast) {
                            historical = decoded.map(\.1)
                            break
                        }
                    }
                }
                let report: [String: Any] = [
                    "data": "live-local-read-only", "geminiStatus": gemini?.health.rawValue ?? "unknown",
                    "geminiRecords": connections.snapshot.gemini.count,
                    "geminiTokens": connections.snapshot.gemini.reduce(0) { $0 + $1.tokens.total },
                    "geminiHistoricalRecordsDecoded": historical.count,
                    "geminiHistoricalTokensDecoded": historical.reduce(0) { $0 + $1.tokens.total },
                    "magpieSummary": gateway?.summaryHealth.rawValue ?? "disabled",
                    "magpieRequests": gateway?.requestsHealth.rawValue ?? "disabled",
                    "magpieRequestRows": gateway?.requests.count ?? 0,
                    "magpieRequestTotal": gateway?.requestCount ?? 0,
                    "magpieQuotas": gateway?.quotasHealth.rawValue ?? "disabled",
                    "magpieQuotaCards": gateway?.quotas.count ?? 0
                ]
                try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
                    .write(to: folder.appendingPathComponent("live-inspection.json"))
                print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), as: UTF8.self))
            } catch { fputs("Native connection capture failed: \(error)\n", stderr) }
        }
        if !CommandLine.arguments.contains("--capture-agent-connections") {
            withExtendedLifetime(delegate) { app.run() }
        }
        connections.stop()
        defaults.removePersistentDomain(forName: domain)
        exit(0)
    }
    private static func capture<Content: View>(_ content: Content, width: CGFloat, height: CGFloat, to file: URL) throws {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        host.effectiveAppearance.performAsCurrentDrawingAppearance {
            host.cacheDisplay(in: host.bounds, to: bitmap)
        }
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: file)
    }

}
#endif
