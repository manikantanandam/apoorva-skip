//
//  SyncCursorCrashKeys.swift
//  ApoorvaAppCore
//

import Foundation
import ApoorvaServices

/// Mirrors every collection's delta-sync cursor into one Crashlytics custom key (`sync_cursors`), so a
/// report from a device that isn't seeing fresh data shows the cutoff each pull used. Delta pulls query
/// from `cursor - 10 min` (`SyncCursor.overlap`). One key, not one per collection, to stay under
/// Crashlytics' 64-key limit; `n` marks a collection with no cursor (full pull).
final class SyncCursorCrashKeys: @unchecked Sendable {
    private let crashReporting: CrashReportingServicing
    private let lock = NSLock()
    private var cursors: [String: String] = [:]

    init(crashReporting: CrashReportingServicing) {
        self.crashReporting = crashReporting
    }

    func record(entity: String, timestamp: TimeInterval?, isWrite: Bool) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withTimeZone]
        let value = timestamp.map { formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? "n"
        lock.lock()
        cursors[entity] = value
        // Crashlytics values cap at 1024 characters.
        let joined = String(cursors.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ";").prefix(1000))
        lock.unlock()
        crashReporting.setCustomKey(joined, forKey: "sync_cursors")
        crashReporting.log("sync cursor \(isWrite ? "advanced" : "read") \(entity)=\(value)")
    }
}
