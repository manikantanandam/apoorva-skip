//
//  AdminButtonStyles.swift
//  ApoorvaAdmin
//

import SwiftUI

/// A single ButtonStyle type with a `kind`, so ternary expressions picking between
/// `.adminPrimary`/`.adminSecondary`/`.adminDestructive` type-check (all three share one type).
struct AdminButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }

    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        switch kind {
        case .primary: filled(AdminTheme.accent, configuration: configuration)
        case .destructive: filled(AdminTheme.danger, configuration: configuration)
        case .secondary: outlined(configuration: configuration)
        }
    }

    private func filled(_ color: Color, configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, AdminTheme.Spacing.md)
            .padding(.vertical, AdminTheme.Spacing.xs + 2)
            .background(color.opacity(configuration.isPressed ? 0.75 : 1),
                        in: RoundedRectangle(cornerRadius: AdminTheme.Radius.sm, style: .continuous))
            .foregroundStyle(.white)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.adminQuick, value: configuration.isPressed)
    }

    private func outlined(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, AdminTheme.Spacing.md)
            .padding(.vertical, AdminTheme.Spacing.xs + 2)
            .background(AdminTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: AdminTheme.Radius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AdminTheme.Radius.sm, style: .continuous)
                    .strokeBorder(AdminTheme.border)
            )
            .foregroundStyle(AdminTheme.textPrimary)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.adminQuick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == AdminButtonStyle {
    static var adminPrimary: AdminButtonStyle { AdminButtonStyle(kind: .primary) }
    static var adminSecondary: AdminButtonStyle { AdminButtonStyle(kind: .secondary) }
    static var adminDestructive: AdminButtonStyle { AdminButtonStyle(kind: .destructive) }
}
