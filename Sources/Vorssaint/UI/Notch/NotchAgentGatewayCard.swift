// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The overview's gateway scope is explicitly separate from native accounting.
struct NotchAgentGatewayCard: View {
    let reading: MagpieUsageReading?
    let health: AgentConnectionHealth
    let onOpen: () -> Void
    @ObservedObject private var l10n = L10n.shared
    private var text: AgentConnectionStrings { AgentConnectionStrings(language: l10n.language) }

    var body: some View {
        NotchAgentCardChrome {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("magpie · " + text[.readOnly]).font(.system(size: 11, weight: .medium))
                    Spacer()
                    Button(action: onOpen) { Image(systemName: "arrow.up.forward") }
                        .buttonStyle(.plain).accessibilityLabel(text[.title])
                }
                if let reading { MagpieUsageDetails(reading: reading, compact: true) }
                if reading == nil || health == .partial || health == .checking {
                    Text(text.status(health)).font(.caption).foregroundStyle(.secondary)
                }
                Text(text[.separate]).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .frame(height: 150)
    }
}
