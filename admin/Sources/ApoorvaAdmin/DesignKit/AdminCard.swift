//
//  AdminCard.swift
//  ApoorvaAdmin
//

import SwiftUI

private struct AdminCardModifier: ViewModifier {
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(AdminTheme.surface, in: RoundedRectangle(cornerRadius: AdminTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AdminTheme.Radius.md, style: .continuous)
                    .strokeBorder(AdminTheme.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(AdminTheme.Shadow.opacity), radius: AdminTheme.Shadow.radius, y: AdminTheme.Shadow.y)
    }
}

extension View {
    func adminCard(padding: CGFloat = AdminTheme.Spacing.md) -> some View {
        modifier(AdminCardModifier(padding: padding))
    }
}
