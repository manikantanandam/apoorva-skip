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
        VStack(spacing: 16) {
            Text("Apoorva Admin").font(.largeTitle.bold())
            EnvironmentSwitcher(current: session.environment) { session.signOut() }
                .frame(maxWidth: 320)
            Form {
                TextField("Email", text: $email)
                    .textContentType(.username)
                SecureField("Password", text: $password)
                    .textContentType(.password)
            }
            .formStyle(.columns)
            .frame(maxWidth: 320)
            if let message = session.errorMessage {
                Text(message).foregroundStyle(.red).font(.callout)
            }
            Button("Sign In") {
                Task { await session.signIn(email: email, password: password) }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(email.isEmpty || password.isEmpty || isSigningIn)
            if isSigningIn { ProgressView().controlSize(.small) }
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
            Label("Access denied", systemImage: "lock.fill")
        } description: {
            Text(reason.message)
        } actions: {
            Button("Back to Sign In") { session.returnToSignIn() }
        }
        .frame(minWidth: 480, minHeight: 320)
    }
}
