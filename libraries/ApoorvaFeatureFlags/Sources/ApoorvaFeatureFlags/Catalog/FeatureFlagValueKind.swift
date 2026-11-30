//
//  FeatureFlagValueKind.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum FeatureFlagValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}
