//
//  LoginView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

struct LoginView: View {
    let session: AdminSessionModel
    @State private var email = ""
    @State private var password = ""

    private var isSigningIn: Bool { session.state == .signingIn }

    var body: some View {
        VStack(spacing: AdminTheme.Spacing.lg) {
            VStack(spacing: AdminTheme.Spacing.sm) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 36))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(AdminTheme.accent)
                Text("Apoorva Admin").font(.title.bold())
            }
            EnvironmentSwitcher(current: session.environment) { session.signOut() }
                .frame(maxWidth: 320)
            VStack(spacing: AdminTheme.Spacing.md) {
                Form {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                }
                .formStyle(.columns)
                InlineBanner(message: session.errorMessage)
                Button("Sign In") {
                    Task { await session.signIn(email: email, password: password) }
                }
                .buttonStyle(.adminPrimary)
                .keyboardShortcut(.defaultAction)
                .disabled(email.isEmpty || password.isEmpty || isSigningIn)
                if isSigningIn { ProgressView().controlSize(.small) }
            }
            .frame(maxWidth: 320)
            .animation(.adminQuick, value: session.errorMessage)
        }
        .padding(40)
        .frame(minWidth: 480, minHeight: 360)
    }
}

struct DeniedView: View {
    let reason: AdminAccessDenial
    let session: AdminSessionModel

    var body: some View {
        ContentUnavailableView {
            Label("Access denied", systemImage: "lock.fill").foregroundStyle(AdminTheme.danger)
        } description: {
            Text(reason.message)
        } actions: {
            Button("Back to Sign In") { session.returnToSignIn() }
                .buttonStyle(.adminSecondary)
        }
        .frame(minWidth: 480, minHeight: 320)
    }
}
