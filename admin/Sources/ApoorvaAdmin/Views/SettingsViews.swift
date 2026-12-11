//
//  SettingsViews.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore
import ApoorvaModels

struct ProfileView: View {
    let user: AppUser
    let session: AdminSessionModel

    var body: some View {
        Form {
            Section("Profile") {
                LabeledContent("Name", value: user.name.isEmpty ? "—" : user.name)
                LabeledContent("Email", value: user.email)
                LabeledContent("Role") { StatusBadge(text: user.role.rawValue, tone: .accent) }
                LabeledContent("User ID") { Text(user.id).textSelection(.enabled) }
            }
            Section {
                Button("Sign Out", role: .destructive) { session.signOut() }
                    .buttonStyle(.adminDestructive)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Profile")
    }
}

struct SettingsView: View {
    @Bindable var session: AdminSessionModel

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    var body: some View {
        Form {
            Section("Environment") {
                LabeledContent("Running") { EnvironmentBadge(environment: session.environment) }
                LabeledContent("Firebase project", value: AdminFirebaseConfig.activeProjectId ?? "—")
                EnvironmentSwitcher(current: session.environment) { session.signOut() }
                Text("Switching signs you out and restarts the console against the other Firebase project.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Safety") {
                Toggle("Read-only mode", isOn: $session.isReadOnly)
                Text(session.environment.requiresStrictConfirmation
                     ? "Starts on in production. Turn it off to make changes; production edits also ask you to type the name or id."
                     : "Blocks every write in the console while on.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("About") {
                LabeledContent("Version", value: version)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }
}

/// Debug ↔ production picker. Picking the other one offers "Switch & Restart"; production asks for confirmation.
struct EnvironmentSwitcher: View {
    let current: AdminEnvironment
    let beforeSwitch: () -> Void
    @State private var selection: AdminEnvironment
    @State private var isConfirming = false

    init(current: AdminEnvironment, beforeSwitch: @escaping () -> Void) {
        self.current = current
        self.beforeSwitch = beforeSwitch
        _selection = State(initialValue: current)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Environment", selection: $selection) {
                ForEach(AdminEnvironment.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            if selection != current {
                Button("Switch to \(selection.displayName) & Restart") { isConfirming = true }
                    .buttonStyle(selection.requiresStrictConfirmation ? .adminDestructive : .adminPrimary)
            }
        }
        .alert("Switch to \(selection.displayName)?", isPresented: $isConfirming) {
            Button("Switch & Restart", role: selection.requiresStrictConfirmation ? .destructive : nil) {
                AdminFirebaseConfig.switchEnvironment(to: selection, beforeSwitch: beforeSwitch)
            }
            Button("Cancel", role: .cancel) { selection = current }
        } message: {
            Text(selection.requiresStrictConfirmation
                 ? "You'll be working on live production data. The console starts in read-only mode."
                 : "You'll be signed out and the console restarts on the debug project.")
        }
    }
}
