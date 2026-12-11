//
//  AdminRootView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

/// Sign-in gate: only a `super_admin` reaches the console shell.
struct AdminRootView: View {
    let session: AdminSessionModel
    let services: AdminServices

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                ProgressView("Loading…")
            case .signedOut, .signingIn:
                LoginView(session: session)
            case .denied(let reason):
                DeniedView(reason: reason, session: session)
            case .ready(let user):
                AdminShellView(session: session, user: user, services: services)
            }
        }
        .task { session.start() }
    }
}

struct ConfigurationErrorView: View {
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Can't start", systemImage: "exclamationmark.triangle").foregroundStyle(AdminTheme.danger)
        } description: {
            Text(message)
        }
        .frame(minWidth: 480, minHeight: 320)
    }
}
