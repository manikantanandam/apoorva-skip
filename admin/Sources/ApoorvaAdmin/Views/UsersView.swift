//
//  UsersView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore
import ApoorvaModels

struct UsersView: View {
    let session: AdminSessionModel
    @State var model: UsersViewModel
    @State private var selection: AdminUserSummary.ID?

    private var selected: AdminUserSummary? {
        model.users.first { $0.id == selection }
    }

    var body: some View {
        HSplitView {
            Table(model.filtered, selection: $selection) {
                TableColumn("Email", value: \.email)
                TableColumn("Name", value: \.name)
                TableColumn("Role") { Text($0.rawRole.isEmpty ? "—" : $0.rawRole) }
                    .width(90)
                TableColumn("Orgs") { Text("\($0.assignedOrgIds.count)") }
                    .width(50)
                TableColumn("Disabled") { Text($0.isDisabled ? "Yes" : "") }
                    .width(70)
            }
            .adminCard(padding: AdminTheme.Spacing.xs)
            .padding(AdminTheme.Spacing.sm)
            .frame(minWidth: 460)

            if let user = selected {
                UserDetailView(session: session, model: model, user: user)
                    .id(user.id)
                    .padding(.vertical, AdminTheme.Spacing.sm)
                    .frame(minWidth: 300, idealWidth: 340, maxWidth: 420)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.adminSelection, value: selection)
        .overlay { if model.isLoading && model.users.isEmpty { ProgressView() } }
        .searchable(text: $model.searchText, prompt: "Search users")
        .navigationTitle("Users")
        .toolbar {
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } } }
        }
        .safeAreaInset(edge: .bottom) { InlineBanner(message: model.errorMessage) }
        .animation(.adminQuick, value: model.errorMessage)
        .task { await model.load() }
    }
}

private struct UserDetailView: View {
    let session: AdminSessionModel
    let model: UsersViewModel
    let user: AdminUserSummary

    @State private var role: AppUserRole = .standard
    @State private var reason = ""
    @State private var isApplying = false

    private var hasReason: Bool { !reason.trimmingCharacters(in: .whitespaces).isEmpty }
    private var canWrite: Bool { !session.isReadOnly && !isApplying && hasReason }

    var body: some View {
        Form {
            Section("User") {
                LabeledContent("Email", value: user.email)
                LabeledContent("Name", value: user.name.isEmpty ? "—" : user.name)
                LabeledContent("ID", value: user.id)
                LabeledContent("Role") {
                    StatusBadge(text: user.rawRole.isEmpty ? "—" : user.rawRole,
                                tone: user.isDisabled ? .danger : .accent)
                }
                LabeledContent("Orgs", value: user.assignedOrgIds.isEmpty ? "—" : user.assignedOrgIds.joined(separator: ", "))
            }
            Section("Change") {
                TextField("Reason (audited)", text: $reason)
                Picker("Role", selection: $role) {
                    ForEach(AppUserRole.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Button("Set Role") {
                    run { await model.setRole(of: user, to: role, reason: reason) }
                }
                .buttonStyle(.adminPrimary)
                .disabled(!canWrite || role == user.role)
                Button(user.isDisabled ? "Re-enable User" : "Disable User", role: user.isDisabled ? nil : .destructive) {
                    run { await model.setDisabled(user, !user.isDisabled, reason: reason) }
                }
                .buttonStyle(user.isDisabled ? .adminSecondary : .adminDestructive)
                .disabled(!canWrite)
                if session.isReadOnly {
                    Text("Read-only mode is on.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { role = user.role ?? .standard }
    }

    private func run(_ change: @escaping () async -> Bool) {
        isApplying = true
        Task {
            if await change() { reason = "" }
            isApplying = false
        }
    }
}
