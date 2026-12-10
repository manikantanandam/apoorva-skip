//
//  AdminFirebaseConfig.swift
//  ApoorvaAdmin
//

import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import ApoorvaAdminCore
import ManiLogger

private let logger = AppLogger(category: .network)

/// Points Firebase at the selected environment. Plists are not bundled (they hold project keys); drop
/// `GoogleService-Info-<environment>.plist` in `~/Library/Application Support/ApoorvaAdmin/`, or set
/// `APOORVA_ADMIN_FIREBASE_PLIST` to a full path.
enum AdminFirebaseConfig {
    /// `APOORVA_ADMIN_ENV` = production | staging | emulator. Defaults to the emulator so a bare launch can't touch live data.
    static var environment: AdminEnvironment {
        ProcessInfo.processInfo.environment["APOORVA_ADMIN_ENV"].flatMap(AdminEnvironment.init(rawValue:)) ?? .emulator
    }

    static func plistURL(for environment: AdminEnvironment) -> URL {
        if let path = ProcessInfo.processInfo.environment["APOORVA_ADMIN_FIREBASE_PLIST"] {
            return URL(fileURLWithPath: path)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/ApoorvaAdmin/GoogleService-Info-\(environment.rawValue).plist")
    }

    /// Returns a message when the app can't start (shown instead of the console).
    @MainActor
    static func configure(_ environment: AdminEnvironment) -> String? {
        let url = plistURL(for: environment)
        guard let options = FirebaseOptions(contentsOfFile: url.path) else {
            return "Firebase config not found at \(url.path)."
        }
        FirebaseApp.configure(options: options)
        if let emulator = environment.emulatorHost {
            Auth.auth().useEmulator(withHost: emulator.host, port: 9099)
            Firestore.firestore().useEmulator(withHost: emulator.host, port: emulator.port)
        }
        logger.info("Configured Firebase for \(environment.displayName)")
        return nil
    }
}
