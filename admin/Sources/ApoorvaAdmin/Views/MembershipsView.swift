//
//  MembershipsView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore
import ApoorvaModels

/// Assign users to organizations and organizations to users, with the current links on each side.
struct MembershipsView: View {
    let session: AdminSessionModel
    @State var model: MembershipsViewModel
    @State private var orgSelection: AdminOrgSummary.ID?
    @State private var userSelection: AdminUserSummary.ID?

    var body: some View {
        HSplitView {
            VStack(spacing: AdminTheme.Spacing.sm) {
                Picker("Mode", selection: $model.mode) {
                    ForEach(MembershipsViewModel.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                switch model.mode {
                case .byOrganization:
                    Table(model.filteredOrganizations, selection: $orgSelection) {
                        TableColumn("Organization", value: \.name)
                        TableColumn("Status") { Text($0.rawStatus.isEmpty ? "—" : $0.rawStatus) }
                            .width(80)
                    }
                    .adminCard(padding: AdminTheme.Spacing.xs)
                case .byUser:
                    Table(model.filteredUsers, selection: $userSelection) {
                        TableColumn("Email", value: \.email)
                        TableColumn("Orgs") { Text("\($0.assignedOrgIds.count)") }
                            .width(50)
                    }
                    .adminCard(padding: AdminTheme.Spacing.xs)
                }
            }
            .padding(AdminTheme.Spacing.sm)
            .frame(minWidth: 320)

            detail
                .padding(.vertical, AdminTheme.Spacing.sm)
                .frame(minWidth: 380, idealWidth: 440)
        }
        .overlay { if model.isLoading && model.organizations.isEmpty { ProgressView() } }
        .searchable(text: $model.searchText, prompt: model.mode == .byOrganization ? "Search organizations" : "Search users")
        .navigationTitle("Memberships")
        .toolbar {
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } } }
        }
        .safeAreaInset(edge: .bottom) { InlineBanner(message: model.errorMessage) }
        .animation(.adminQuick, value: model.errorMessage)
        .task { await model.load() }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.mode {
        case .byOrganization:
            if let org = model.organizations.first(where: { $0.id == orgSelection }) {
                OrgMembersView(session: session, model: model, org: org).id(org.id)
            } else {
                ContentUnavailableView("Select an organization", systemImage: "building.2",
                                       description: Text("See its users, and add or remove them."))
            }
        case .byUser:
            if let user = model.users.first(where: { $0.id == userSelection }) {
                UserOrgsView(session: session, model: model, user: user).id(user.id)
            } else {
                ContentUnavailableView("Select a user", systemImage: "person.2",
                                       description: Text("See their organizations, and add or remove them."))
            }
        }
    }
}

/// Reason field and read-only note shared by both detail panels.
private struct ChangeFooter: View {
    let session: AdminSessionModel
    @Binding var reason: String

    var body: some View {
        TextField("Reason (audited)", text: $reason, prompt: Text("Required to change a role, add or remove"))
        if session.isReadOnly {
            Text("Read-only mode is on.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The role badge as a menu: picking another role calls `onChange`.
private struct RoleMenu: View {
    let role: String
    let isEnabled: Bool
    let onChange: (OrgRole) -> Void

    var body: some View {
        Menu {
            ForEach(OrgRole.allCases, id: \.self) { option in
                Button(option.title + (option.rawValue == role ? "  ✓" : "")) { onChange(option) }
                    .disabled(option.rawValue == role)
            }
        } label: {
            StatusBadge(text: role.isEmpty ? "—" : role, tone: role == OrgRole.owner.rawValue ? .accent : .neutral)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .disabled(!isEnabled)
        .help(isEnabled ? "Change role" : "Enter a reason first")
    }
}

private struct OrgMembersView: View {
    let session: AdminSessionModel
    let model: MembershipsViewModel
    let org: AdminOrgSummary

    @State private var userId: AdminUserSummary.ID?
    @State private var role: OrgRole = .cashier
    @State private var reason = ""
    @State private var isApplying = false
    @State private var removing: AdminMemberRow?

    private var canWrite: Bool {
        !session.isReadOnly && !isApplying && !reason.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Form {
            Section("Reason for changes") {
                ChangeFooter(session: session, reason: $reason)
            }
            Section("Users in \(org.name) (\(model.members.count))") {
                if model.members.isEmpty {
                    Text("No users in this organization.").foregroundStyle(.secondary)
                }
                ForEach(model.members) { member in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(member.user.email)
                            if !member.user.name.isEmpty {
                                Text(member.user.name).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        RoleMenu(role: member.orgRole, isEnabled: canWrite) { newRole in
                            apply { await model.setRole(userId: member.user.id, inOrg: org.id, to: newRole, reason: reason) }
                        }
                        Button("Remove", role: .destructive) { removing = member }
                            .buttonStyle(.adminDestructive)
                            .disabled(!canWrite)
                    }
                }
            }
            Section("Add user") {
                Picker("User", selection: $userId) {
                    ForEach(model.candidates(for: org.id)) { Text($0.email).tag(AdminUserSummary.ID?.some($0.id)) }
                }
                Picker("Role", selection: $role) {
                    ForEach(OrgRole.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if role == .owner {
                    Text("Owners have full control of this organization.").font(.caption).foregroundStyle(AdminTheme.warning)
                }
                Button("Add to Organization") {
                    guard let userId else { return }
                    apply { await model.add(userId: userId, toOrg: org.id, role: role, reason: reason) }
                }
                .buttonStyle(.adminPrimary)
                .disabled(!canWrite || userId == nil)
            }
        }
        .formStyle(.grouped)
        .task { await model.loadMembers(of: org.id) }
        .onAppear(perform: selectFirstCandidate)
        .onChange(of: model.candidates(for: org.id).map(\.id)) { selectFirstCandidate() }
        .confirmationDialog("Remove \(removing?.user.email ?? "") from \(org.name)?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                guard let member = removing else { return }
                apply { await model.remove(userId: member.user.id, fromOrg: org.id, reason: reason) }
            }
        }
    }

    /// The picker always shows a real choice, so what's displayed is what "Add" uses.
    private func selectFirstCandidate() {
        let candidates = model.candidates(for: org.id)
        if userId == nil || !candidates.contains(where: { $0.id == userId }) { userId = candidates.first?.id }
    }

    private func apply(_ change: @escaping () async -> Bool) {
        isApplying = true
        Task {
            if await change() {
                reason = ""
                userId = nil
                await model.loadMembers(of: org.id)
            }
            isApplying = false
        }
    }
}

private struct UserOrgsView: View {
    let session: AdminSessionModel
    let model: MembershipsViewModel
    let user: AdminUserSummary

    @State private var orgId: AdminOrgSummary.ID?
    @State private var role: OrgRole = .cashier
    @State private var reason = ""
    @State private var isApplying = false
    @State private var removing: AdminUserOrgRow?

    private var canWrite: Bool {
        !session.isReadOnly && !isApplying && !reason.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Form {
            Section("Reason for changes") {
                ChangeFooter(session: session, reason: $reason)
            }
            Section("Organizations of \(user.email) (\(model.userOrgs.count))") {
                if model.userOrgs.isEmpty {
                    Text("Not a member of any organization.").foregroundStyle(.secondary)
                }
                ForEach(model.userOrgs) { row in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(row.org?.name ?? row.orgId)
                            if row.org == nil {
                                Text("Organization not found").font(.caption).foregroundStyle(AdminTheme.warning)
                            }
                        }
                        Spacer()
                        RoleMenu(role: row.orgRole, isEnabled: canWrite) { newRole in
                            apply { await model.setRole(userId: user.id, inOrg: row.orgId, to: newRole, reason: reason) }
                        }
                        Button("Remove", role: .destructive) { removing = row }
                            .buttonStyle(.adminDestructive)
                            .disabled(!canWrite)
                    }
                }
            }
            Section("Add to organization") {
                Picker("Organization", selection: $orgId) {
                    ForEach(model.candidateOrgs(for: user.id)) { Text($0.name).tag(AdminOrgSummary.ID?.some($0.id)) }
                }
                Picker("Role", selection: $role) {
                    ForEach(OrgRole.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if role == .owner {
                    Text("Owners have full control of the organization.").font(.caption).foregroundStyle(AdminTheme.warning)
                }
                Button("Add to Organization") {
                    guard let orgId else { return }
                    apply { await model.add(userId: user.id, toOrg: orgId, role: role, reason: reason) }
                }
                .buttonStyle(.adminPrimary)
                .disabled(!canWrite || orgId == nil)
            }
        }
        .formStyle(.grouped)
        .task { await model.loadOrgs(of: user.id) }
        .onAppear(perform: selectFirstCandidate)
        .onChange(of: model.candidateOrgs(for: user.id).map(\.id)) { selectFirstCandidate() }
        .confirmationDialog("Remove \(user.email) from \(removing?.org?.name ?? removing?.orgId ?? "")?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                guard let row = removing else { return }
                apply { await model.remove(userId: user.id, fromOrg: row.orgId, reason: reason) }
            }
        }
    }

    private func selectFirstCandidate() {
        let candidates = model.candidateOrgs(for: user.id)
        if orgId == nil || !candidates.contains(where: { $0.id == orgId }) { orgId = candidates.first?.id }
    }

    private func apply(_ change: @escaping () async -> Bool) {
        isApplying = true
        Task {
            if await change() {
                reason = ""
                orgId = nil
                await model.loadOrgs(of: user.id)
            }
            isApplying = false
        }
    }
}
