//
//  InlineBanner.swift
//  ApoorvaAdmin
//

import SwiftUI

/// Replacement for the old local `ErrorBanner`. Same drop-in signature (`message:`, defaults to
/// error tone) plus an optional tone for success/info/warning use.
struct InlineBanner: View {
    enum Tone {
        case error, warning, info, success

        var color: Color {
            switch self {
            case .error: AdminTheme.danger
            case .warning: AdminTheme.warning
            case .info: AdminTheme.accent
            case .success: AdminTheme.success
            }
        }

        var systemImage: String {
            switch self {
            case .error: "exclamationmark.triangle.fill"
            case .warning: "exclamationmark.circle.fill"
            case .info: "info.circle.fill"
            case .success: "checkmark.circle.fill"
            }
        }
    }

    let message: String?
    var tone: Tone = .error

    var body: some View {
        if let message {
            HStack(spacing: AdminTheme.Spacing.sm) {
                Image(systemName: tone.systemImage).foregroundStyle(tone.color)
                Text(message).font(.callout).foregroundStyle(tone.color)
                Spacer(minLength: 0)
            }
            .padding(AdminTheme.Spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone.color.opacity(0.1), in: RoundedRectangle(cornerRadius: AdminTheme.Radius.sm, style: .continuous))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
