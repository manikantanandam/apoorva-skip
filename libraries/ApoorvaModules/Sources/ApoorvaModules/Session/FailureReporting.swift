//
//  FailureReporting.swift
//  ApoorvaModules
//

import ManiLogger

private let logger = AppLogger(category: .ui)

/// Records a failed user action. The log sink in `AppContainer` forwards error-level entries to
/// Crashlytics as non-fatals, so one call here covers the log file and crash reporting.
/// `context` is a stable `area.action` name; only the error type is logged, as the message can hold data.
func reportFailure(_ context: String, _ error: Error) {
    logger.error("\(context) failed: \(type(of: error))")
}
