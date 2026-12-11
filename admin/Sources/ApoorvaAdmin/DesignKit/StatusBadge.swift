//
//  StatusBadge.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

struct StatusBadge: View {
    enum Tone {
        case success, warning, danger, neutral, accent

        var color: Color {
            switch self {
            case .success: AdminTheme.success
            case .warning: AdminTheme.warning
            case .danger: AdminTheme.danger
            case .neutral: AdminTheme.textMuted
            case .accent: AdminTheme.accent
            }
        }
    }

    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.color.opacity(0.16), in: Capsule())
            .foregroundStyle(tone.color)
    }
}

/// Thin convenience wrapper so existing `EnvironmentBadge(environment:)` call sites need no change.
struct EnvironmentBadge: View {
    let environment: AdminEnvironment

    var body: some View {
        switch environment {
        case .production:
            StatusBadge(text: environment.displayName.uppercased(), tone: .danger)
        case .debug:
            StatusBadge(text: environment.displayName.uppercased(), tone: .success)
        }
    }
}
