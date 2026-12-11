//
//  AdminContainer.swift
//  ApoorvaAdmin
//

import Foundation
import ApoorvaServices
import ApoorvaAdminCore

/// Composition root for the console: builds the services once and hands them down. No singletons.
@MainActor
final class AdminContainer {
    let environment: AdminEnvironment
    let session: AdminSessionModel
    let services: AdminServices
    /// Must stay alive for the whole run: its deinit cancels the task that turns Firebase auth changes into sessions.
    private let userService: UserService

    init(environment: AdminEnvironment) {
        self.environment = environment
        let auth = AuthService()
        let users = UserService(authService: auth)
        self.userService = users
        let session = AdminSessionModel(environment: environment, auth: auth, userService: users)
        self.session = session
        self.services = AdminServices(store: FirebaseFirestoreStore(), gate: session.writeGate,
                                      backupDirectory: AdminBackupStore.defaultDirectory(environment: environment))
    }
}
