//
//  FieldDiffRow.swift
//  ApoorvaAdmin
//

import SwiftUI

/// "Before → after" row with colored chips, replacing raw red/green monospaced +/- diff text.
struct FieldDiffRow: View {
    let field: String
    let beforeText: String
    let afterText: String

    var body: some View {
        VStack(alignment: .leading, spacing: AdminTheme.Spacing.xs) {
            Text(field).font(.callout.bold())
            HStack(spacing: AdminTheme.Spacing.xs) {
                chip(beforeText, tone: .danger)
                Image(systemName: "arrow.right").font(.caption2).foregroundStyle(AdminTheme.textMuted)
                chip(afterText, tone: .success)
            }
        }
    }

    private func chip(_ text: String, tone: StatusBadge.Tone) -> some View {
        Text(text)
            .font(.caption.monospaced())
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tone.color.opacity(0.14), in: RoundedRectangle(cornerRadius: AdminTheme.Radius.sm - 2, style: .continuous))
            .foregroundStyle(tone.color)
    }
}
