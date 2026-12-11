//
//  AdminTheme.swift
//  ApoorvaAdmin
//

import SwiftUI
import AppKit

/// Shared color, spacing and radius tokens for the admin console. Deliberately self-contained
/// SwiftUI/AppKit only — does not depend on ManiSwiftUIComponents (see docs/decisions/admin-app.md:
/// that library is Skip/Android-coupled and this target is macOS-only).
enum AdminTheme {
    static let accent = Color(light: Color(red: 0.25, green: 0.33, blue: 0.95),
                               dark: Color(red: 0.47, green: 0.54, blue: 1.0))

    static let background = Color(light: Color(white: 0.95), dark: Color(white: 0.09))
    static let surface = Color(light: Color(white: 1.0), dark: Color(white: 0.14))
    static let surfaceElevated = Color(light: Color(white: 0.98), dark: Color(white: 0.18))
    static let border = Color(light: Color(white: 0.85), dark: Color(white: 0.26))

    static let textPrimary = Color.primary
    static let textMuted = Color.secondary

    static let success = Color(light: Color(red: 0.15, green: 0.6, blue: 0.35),
                                dark: Color(red: 0.35, green: 0.78, blue: 0.5))
    static let warning = Color(light: Color(red: 0.75, green: 0.5, blue: 0.05),
                                dark: Color(red: 0.95, green: 0.7, blue: 0.25))
    static let danger = Color(light: Color(red: 0.75, green: 0.15, blue: 0.15),
                               dark: Color(red: 0.95, green: 0.42, blue: 0.42))

    enum Radius {
        static let sm: CGFloat = 6
        static let md: CGFloat = 10
        static let lg: CGFloat = 16
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 20
        static let xl: CGFloat = 32
    }

    enum Shadow {
        static let radius: CGFloat = 4
        static let y: CGFloat = 2
        static let opacity: Double = 0.12
    }
}

extension Color {
    /// An adaptive color built from two plain colors, for tokens that aren't in an asset catalog.
    init(light: Color, dark: Color) {
        self = Color(NSColor(name: nil, dynamicProvider: { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(isDark ? dark : light)
        }))
    }
}
