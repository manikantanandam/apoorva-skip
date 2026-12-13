//
//  CrashReportingLogSink.swift
//  ApoorvaAppCore
//

import ManiLogger
import ApoorvaServices

/// Forwards warning+ log entries to the crash reporter's log, so they ride along on crash and
/// non-fatal reports. Keeps the crash-reporting provider out of `ManiLogger`.
/// Error-level entries from `nonFatalCategories` are also recorded as non-fatals; sync, network and
/// auth failures are excluded because their call sites already record the real error.
struct CrashReportingLogSink: LogSink {
    let crashReportingService: CrashReportingServicing
    var minimumLevel: LogLevel = .warning
    var nonFatalCategories: Set<String> = ["ui", "storage", "app", "home"]

    func write(_ entry: LogEntry) {
        guard entry.level >= minimumLevel else { return }
        let line = "\(entry.level.label) [\(entry.category.rawValue)] \(entry.message)"
        crashReportingService.log(line)
        if entry.level >= .error, nonFatalCategories.contains(entry.category.rawValue) {
            crashReportingService.recordNonFatal(LoggedError(category: entry.category.rawValue, message: entry.message),
                                                 context: "log.\(entry.category.rawValue)")
        }
    }
}

/// Stand-in `Error` for a failure that was only logged, so it still shows up in Crashlytics.
struct LoggedError: Error, CustomStringConvertible {
    let category: String
    let message: String
    var description: String { "[\(category)] \(message)" }
}
