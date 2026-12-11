//
//  AdminAnimation.swift
//  ApoorvaAdmin
//

import SwiftUI

/// Named, short spring presets (150-300ms) used everywhere instead of ad-hoc `.animation()` calls,
/// so motion stays consistent and subtle across the console.
extension Animation {
    static let adminSelection = Animation.spring(response: 0.26, dampingFraction: 0.86)
    static let adminSheet = Animation.spring(response: 0.3, dampingFraction: 0.88)
    static let adminPhase = Animation.spring(response: 0.3, dampingFraction: 0.85)
    static let adminQuick = Animation.spring(response: 0.18, dampingFraction: 0.9)
}
