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
    /// Held so the service (and the auth-listening task it owns) lives as long as the session model does.
    @ObservationIgnored private let userService: UserServiceProtocol
    @ObservationIgnored private let sessions: AsyncStream<AppUser?>
    @ObservationIgnored private let policy: AdminAccessPolicy
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var timeoutTask: Task<Void, Never>?
    @ObservationIgnored private let loadingTimeout: Duration
    /// Set when sign-in succeeded but the profile never loaded, so Firebase is still signed in.
    @ObservationIgnored private var needsFreshSignIn = false

    public init(environment: AdminEnvironment,
                auth: AuthServicing,
                userService: UserServiceProtocol,
                policy: AdminAccessPolicy = AdminAccessPolicy(),
                loadingTimeout: Duration = .seconds(10)) {
        self.loadingTimeout = loadingTimeout
        self.environment = environment
        self.auth = auth
        self.userService = userService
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
        armTimeout()
    }

    /// If the session never resolves (auth silent, or the profile read hanging), don't spin forever.
    private func armTimeout() {
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self, loadingTimeout] in
            try? await Task.sleep(for: loadingTimeout)
            guard !Task.isCancelled else { return }
            self?.timedOut()
        }
    }

    private func timedOut() {
        switch state {
        case .loading:
            logger.warning("Auth didn't report a session in time")
            errorMessage = "Couldn't reach the sign-in service. Check your network and keychain access, then try again."
        case .signingIn:
            logger.warning("Signed in but the profile didn't load in time")
            errorMessage = "Signed in, but loading your profile timed out. Check your network, and that your account "
                + "has a user document in this Firebase project."
            // Firebase stays signed in, so a retry with the same account emits no new auth event and the profile
            // would never be re-fetched; the next sign-in starts from a signed-out session instead.
            needsFreshSignIn = true
        default:
            return
        }
        state = .signedOut
    }

    public func signIn(email: String, password: String) async {
        errorMessage = nil
        if needsFreshSignIn {
            needsFreshSignIn = false
            try? auth.logout()
        }
        state = .signingIn
        armTimeout()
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
