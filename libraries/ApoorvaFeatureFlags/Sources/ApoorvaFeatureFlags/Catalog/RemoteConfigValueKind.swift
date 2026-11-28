//
//  RemoteConfigValueKind.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum RemoteConfigValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}
