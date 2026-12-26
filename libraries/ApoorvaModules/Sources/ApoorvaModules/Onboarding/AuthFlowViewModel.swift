//
//  AuthFlowViewModel.swift
//  ApoorvaModules
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaServices

/// Register, verify email, forgot password, link accounts and the phone/Google entry points
/// (designs 03–12). Navigation happens in the coordinator; this only does the work.
@MainActor
@Observable
public final class AuthFlowViewModel {
    public var name = ""
    public var email = ""
    public var password = ""
    public var phone = ""
    public var otp = ""
    public var acceptedTerms = false
    public var isWorking = false
    public var errorMessage: String?
    public var infoMessage: String?
    public private(set) var resendAvailableAt: Date?

    private let authService: AuthServicing
    private let crashReportingService: CrashReportingServicing

    public init(authService: AuthServicing, crashReportingService: CrashReportingServicing = NoOpCrashReportingService()) {
        self.authService = authService
        self.crashReportingService = crashReportingService
    }

    // MARK: Validation

    public var isEmailValid: Bool {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("@") && trimmed.contains(".") && trimmed.count >= 5
    }

    public var passwordStrength: String {
        switch password.count {
        case 0: ""
        case 1..<6: "Too short — use at least 6 characters"
        case 6..<10: password.rangeOfCharacter(from: .decimalDigits) == nil ? "Okay — add a number to make it stronger" : "Good"
        default: "Strong"
        }
    }

    public var canRegister: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && isEmailValid && password.count >= 6 && acceptedTerms
    }

    public var isPhoneValid: Bool {
        phone.filter(\.isNumber).count >= 10
    }

    public var secondsUntilResend: Int {
        guard let resendAvailableAt else { return 0 }
        return max(0, Int(resendAvailableAt.timeIntervalSinceNow.rounded(.up)))
    }

    // MARK: Actions

    public func register() async -> Bool {
        guard canRegister else { return false }
        return await run {
            try await self.authService.register(name: self.name.trimmingCharacters(in: .whitespaces),
                                                email: self.email.trimmingCharacters(in: .whitespaces),
                                                password: self.password)
            self.resendAvailableAt = Date().addingTimeInterval(45)
        }
    }

    public func resendVerification() async {
        guard secondsUntilResend == 0 else { return }
        _ = await run {
            try await self.authService.sendEmailVerification()
            self.resendAvailableAt = Date().addingTimeInterval(45)
            self.infoMessage = "We sent a new link."
        }
    }

    /// Returns true once the email is verified.
    public func checkVerified() async -> Bool {
        var verified = false
        _ = await run(context: "auth.refresh") {
            verified = try await self.authService.reloadAccount()?.isEmailVerified ?? false
            if !verified { self.infoMessage = "Not verified yet. Tap the link in your email, then try again." }
        }
        return verified
    }

    public func sendPasswordReset() async -> Bool {
        guard isEmailValid else {
            errorMessage = "Enter the email you signed up with."
            return false
        }
        return await run {
            try await self.authService.sendPasswordReset(email: self.email.trimmingCharacters(in: .whitespaces))
            self.infoMessage = "Check your inbox for a reset link."
        }
    }

    /// Signs in to the existing email account so its other sign-in method can be linked later.
    public func signInToLink() async -> Bool {
        guard !password.isEmpty else { return false }
        return await run {
            try await self.authService.login(email: self.email, password: self.password)
        }
    }

    /// Opens the Google account sheet. A dismissed sheet is not an error, so nothing is shown for it.
    /// The session listener opens the app once Firebase reports the signed-in account.
    /// When registrations are closed, a first-time Google account is signed straight back out.
    public func signInWithGoogle(registrationsOpen: Bool = true) async {
        guard !isWorking else { return }
        clearMessages()
        isWorking = true
        defer { isWorking = false }
        do {
            let isNewUser = try await authService.signInWithGoogle()
            if isNewUser && !registrationsOpen {
                // Signing out alone would leave the account behind, and the retry would no longer look new.
                do {
                    try await authService.deleteCurrentAccount()
                } catch {
                    try? authService.logout()
                }
                errorMessage = "New sign-ups are paused right now. Please try again later."
            }
        } catch AuthServiceError.cancelled {
            return
        } catch AuthServiceError.accountExistsWithDifferentCredential {
            errorMessage = "An account already exists with this email. Sign in with your password instead."
        } catch {
            errorMessage = UserFacingError.message(for: error)
            crashReportingService.recordNonFatal(error, context: "auth.google")
        }
    }

    public func sendOTP() async -> Bool {
        guard isPhoneValid else {
            errorMessage = "Enter a 10-digit phone number."
            return false
        }
        resendAvailableAt = Date().addingTimeInterval(24)
        return true
    }

    /// Phone sign-in needs Firebase phone auth configured; until then this explains why.
    public func verifyOTP() async -> Bool {
        errorMessage = "Phone sign-in isn't set up for this app yet. Use email for now."
        return false
    }

    public func clearMessages() {
        errorMessage = nil
        infoMessage = nil
    }

    private func run(context: String? = nil, _ work: @escaping () async throws -> Void) async -> Bool {
        clearMessages()
        isWorking = true
        defer { isWorking = false }
        do {
            try await work()
            return true
        } catch {
            errorMessage = UserFacingError.message(for: error)
            if let context {
                crashReportingService.recordNonFatal(error, context: context)
            }
            return false
        }
    }
}
