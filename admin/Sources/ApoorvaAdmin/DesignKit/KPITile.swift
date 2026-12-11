//
//  KPITile.swift
//  ApoorvaAdmin
//

import SwiftUI

/// Upgraded replacement for the old local `StatCard`: adds an icon, an accent bar, and an
/// animated numeric transition on the value.
struct KPITile: View {
    let title: String
    let value: String
    let detail: String
    var systemImage: String?
    var tone: StatusBadge.Tone = .accent

    var body: some View {
        VStack(alignment: .leading, spacing: AdminTheme.Spacing.xs) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(tone.color)
                }
                Text(title).font(.caption).foregroundStyle(AdminTheme.textMuted)
            }
            Text(value)
                .font(.title2.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(detail).font(.caption).foregroundStyle(AdminTheme.textMuted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, AdminTheme.Spacing.sm)
        .adminCard()
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: AdminTheme.Radius.sm)
                .fill(tone.color)
                .frame(width: 3)
                .padding(.vertical, AdminTheme.Spacing.sm)
                .padding(.leading, AdminTheme.Spacing.xs)
        }
    }
}
