//
//  AdminFirebaseConfig.swift
//  ApoorvaAdmin
//

import Foundation
import AppKit
import FirebaseCore
import ApoorvaAdminCore
import ManiLogger

private let logger = AppLogger(category: .config)

/// Points Firebase at the selected environment. The debug and production plists are the iOS app's own
/// (`app/Darwin/GoogleService-Info-*.plist`), copied into the app's resources; they are gitignored, so a fresh
/// checkout needs them in place before building. Firebase can't be re-pointed in-process, so switching
/// environments saves the choice and relaunches.
enum AdminFirebaseConfig {
    static var environment: AdminEnvironment {
        AdminEnvironmentStore().current
    }

    /// The project the running app is actually talking to.
    static var activeProjectId: String? {
        FirebaseApp.app()?.options.projectID
    }

    /// `APOORVA_ADMIN_FIREBASE_PLIST` (a full path) overrides the bundled plist, e.g. to try another project.
    static func plistURL(for environment: AdminEnvironment) -> URL? {
        if let path = ProcessInfo.processInfo.environment["APOORVA_ADMIN_FIREBASE_PLIST"] {
            return URL(fileURLWithPath: path)
        }
        return Bundle.main.url(forResource: environment.firebasePlistName, withExtension: "plist")
    }

    /// Returns a message when the app can't start (shown instead of the console).
    @MainActor
    static func configure(_ environment: AdminEnvironment) -> String? {
        guard let url = plistURL(for: environment) else {
            return "\(environment.firebasePlistName).plist isn't bundled in this build. "
                + "Put it in app/Darwin/ and rebuild."
        }
        guard let options = FirebaseOptions(contentsOfFile: url.path) else {
            return "Couldn't read Firebase config at \(url.path)."
        }
        FirebaseApp.configure(options: options)
        logger.info("Configured Firebase for \(environment.displayName) (\(options.projectID ?? "?"))")
        return nil
    }

    /// Saves the environment (after `beforeSwitch`, e.g. signing out) and starts a fresh instance of the app.
    @MainActor
    static func switchEnvironment(to target: AdminEnvironment, beforeSwitch: () -> Void) {
        beforeSwitch()
        AdminEnvironmentStore().current = target
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            if let error { logger.error("Relaunch failed: \(error)") }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
