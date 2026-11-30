//
//  FeatureFlagValueKind.swift
//  ApoorvaFeatureFlags
//

import Foundation

enum FeatureFlagValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}
