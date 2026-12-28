//
//  SyncCursorCrashKeys.swift
//  ApoorvaAppCore
//

import Foundation
import ApoorvaServices

/// A watched collection pulled nothing even though the newest record we hold is older than the stale threshold.
struct StaleSyncCursorError: LocalizedError {
    let entity: String
    let ageHours: Int
    var errorDescription: String? { "\(entity) delta pull returned nothing; newest local record is \(ageHours)h old" }
}

/// Tracks every collection's delta-sync cursor and reports it two ways:
/// - Crashlytics custom key `sync_cursors` (+ a log line per read/advance), so any report from a device that isn't
///   seeing fresh data shows the cutoff each pull used. One key, not one per collection, because of Crashlytics'
///   64-key limit; `n` marks a collection with no cursor (full pull). Delta pulls query from `cursor - 10 min`
///   (`SyncCursor.overlap`).
/// - `endPass()`, called after each sync pass: logs `sync_freshness` and records a non-fatal when a watched
///   collection (sales) came back empty while its newest record is older than `staleAfterHours`.
final class SyncCursorCrashKeys: @unchecked Sendable {
    private let crashReporting: CrashReportingServicing
    private let analytics: AnalyticsServicing
    private let staleAfterHours: Int
    private let watched: Set<String>
    private let lock = NSLock()
    private var cursors: [String: String] = [:]
    /// This pass's cursor reads (entity -> stored cursor, epoch s) and which entities then advanced.
    private var passReads: [String: TimeInterval] = [:]
    private var passAdvanced: Set<String> = []
    /// Watched entities already reported this session, so a long outage is one non-fatal, not one per pass.
    private var reported: Set<String> = []

    /// `watched` are SQL entity names (`SyncState.entityName`).
    init(crashReporting: CrashReportingServicing, analytics: AnalyticsServicing,
         staleAfterHours: Int = 72, watched: Set<String> = ["Sale"]) {
        self.crashReporting = crashReporting
        self.analytics = analytics
        self.staleAfterHours = staleAfterHours
        self.watched = watched
    }

    func record(entity: String, timestamp: TimeInterval?, isWrite: Bool) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withTimeZone]
        let value = timestamp.map { formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? "n"
        lock.lock()
        cursors[entity] = value
        if isWrite {
            passAdvanced.insert(entity)
        } else if let timestamp {
            passReads[entity] = timestamp
        }
        // Crashlytics values cap at 1024 characters.
        let joined = String(cursors.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ";").prefix(1000))
        lock.unlock()
        crashReporting.setCustomKey(joined, forKey: "sync_cursors")
        crashReporting.log("sync cursor \(isWrite ? "advanced" : "read") \(entity)=\(value)")
    }

    /// Closes the current pass. A collection that read a cursor but never advanced it pulled nothing (or failed).
    func endPass(now: Date = Date()) {
        lock.lock()
        let reads = passReads
        let advanced = passAdvanced
        passReads = [:]
        passAdvanced = []
        lock.unlock()

        var emptyAges: [String: Int] = [:]
        for (entity, cursor) in reads where !advanced.contains(entity) {
            emptyAges[entity] = max(0, Int(now.timeIntervalSince1970 - cursor) / 3600)
        }
        let stale = emptyAges.filter { $0.value > staleAfterHours }
        let watchedAge = emptyAges.filter { watched.contains($0.key) }.values.max()
        analytics.log(.syncFreshness(advancedCount: advanced.count, emptyCount: emptyAges.count,
                                     oldestEmptyCursorAgeHours: emptyAges.values.max() ?? 0,
                                     staleCount: stale.count, watchedCursorAgeHours: watchedAge))

        for (entity, age) in stale where watched.contains(entity) {
            lock.lock()
            let first = reported.insert(entity).inserted
            lock.unlock()
            guard first else { continue }
            crashReporting.recordNonFatal(StaleSyncCursorError(entity: entity, ageHours: age), context: "sync.stale.\(entity)")
        }
    }
}
