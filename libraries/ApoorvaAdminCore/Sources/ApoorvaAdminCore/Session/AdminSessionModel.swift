//
//  AdminSessionModel.swift
//  ApoorvaAdminCore
//

import Foundation
import Observation
import ApoorvaModels
import ApoorvaServices
import ManiLogger

private let logger = AppLogger(category: .auth)

public enum AdminSessionState: Sendable {
    /// Waiting for the first auth/profile emission.
    case loading
    case signedOut
    case signingIn
    /// Signed in but not allowed in; the session is signed out again.
    case denied(AdminAccessDenial)
    case ready(AppUser)
}

/// `AppUser` isn't `Equatable`; two ready states are the same session when the user id matches.
extension AdminSessionState: Equatable {
    public static func == (lhs: AdminSessionState, rhs: AdminSessionState) -> Bool {
        switch (lhs, rhs) {
        case (.loading, .loading), (.signedOut, .signedOut), (.signingIn, .signingIn): true
        case (.denied(let a), .denied(let b)): a == b
        case (.ready(let a), .ready(let b)): a.id == b.id
        default: false
        }
    }
}

/// Drives the console's sign-in gate: auth + profile in, `AdminAccessPolicy` decision out.
@MainActor
@Observable
public final class AdminSessionModel {
    public private(set) var state: AdminSessionState = .loading
    public private(set) var errorMessage: String?
    public let environment: AdminEnvironment
    /// Blocks every write in the console while on; on by default for production.
    public var isReadOnly: Bool {
        didSet { writeGate.setReadOnly(isReadOnly) }
    }
    /// Shared with the services, which refuse writes while it is read-only.
    @ObservationIgnored public let writeGate: AdminWriteGate

    @ObservationIgnored private let auth: AuthServicing
    @ObservationIgnored private let sessions: AsyncStream<AppUser?>
    @ObservationIgnored private let policy: AdminAccessPolicy
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(environment: AdminEnvironment,
                auth: AuthServicing,
                userService: UserServiceProtocol,
                policy: AdminAccessPolicy = AdminAccessPolicy()) {
        self.environment = environment
        self.auth = auth
        self.sessions = userService.userSessionStream
        self.policy = policy
        self.isReadOnly = environment.requiresStrictConfirmation
        self.writeGate = AdminWriteGate(isReadOnly: environment.requiresStrictConfirmation)
    }

    /// Starts consuming the session stream. Safe to call more than once.
    public func start() {
        guard task == nil else { return }
        task = Task { [weak self, sessions] in
            for await user in sessions {
                self?.apply(user)
            }
        }
    }

    public func signIn(email: String, password: String) async {
        errorMessage = nil
        state = .signingIn
        do {
            try await auth.login(email: email, password: password)
        } catch {
            logger.error("Admin sign-in failed: \(error)")
            errorMessage = error.localizedDescription
            state = .signedOut
        }
    }

    public func signOut() {
        do {
            try auth.logout()
        } catch {
            logger.error("Admin sign-out failed: \(error)")
            errorMessage = error.localizedDescription
        }
    }

    /// Leaves the denied screen. The session was already signed out when access was denied.
    public func returnToSignIn() {
        errorMessage = nil
        state = .signedOut
    }

    private func apply(_ user: AppUser?) {
        switch policy.evaluate(user) {
        case .allowed:
            if let user { state = .ready(user) }
        case .denied(.notSignedIn):
            // A just-denied sign-out lands here too; keep the denial message visible.
            if case .denied = state { return }
            state = .signedOut
        case .denied(let reason):
            logger.warning("Admin access denied: \(reason.message)")
            state = .denied(reason)
            try? auth.logout()
        }
    }
}
