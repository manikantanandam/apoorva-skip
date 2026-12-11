//
//  PhaseStepper.swift
//  ApoorvaAdmin
//

import SwiftUI

/// Horizontal step indicator (e.g. Configure → Scan → Review → Apply → Done) with an animated
/// progress fill, used by the Migrations screen.
struct PhaseStepper: View {
    let steps: [String]
    let currentIndex: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, label in
                HStack(spacing: AdminTheme.Spacing.xs) {
                    Circle()
                        .fill(index <= currentIndex ? AdminTheme.accent : AdminTheme.border)
                        .frame(width: 8, height: 8)
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(index <= currentIndex ? AdminTheme.textPrimary : AdminTheme.textMuted)
                }
                if index < steps.count - 1 {
                    Rectangle()
                        .fill(index < currentIndex ? AdminTheme.accent : AdminTheme.border)
                        .frame(height: 1.5)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, AdminTheme.Spacing.xs)
                }
            }
        }
        .animation(.adminPhase, value: currentIndex)
    }
}
