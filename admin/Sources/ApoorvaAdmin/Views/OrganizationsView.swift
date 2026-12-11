//
//  OrganizationsView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

struct OrganizationsView: View {
    let session: AdminSessionModel
    @State var model: OrganizationsViewModel
    @State private var selection: AdminOrgSummary.ID?

    private var selected: AdminOrgSummary? {
        model.organizations.first { $0.id == selection }
    }

    var body: some View {
        HSplitView {
            Table(model.filtered, selection: $selection) {
                TableColumn("Name", value: \.name)
                TableColumn("Status") { Text($0.rawStatus.isEmpty ? "—" : $0.rawStatus) }
                    .width(90)
                TableColumn("Created") { org in
                    Text(org.createdAt?.formatted(date: .abbreviated, time: .omitted) ?? "—")
                }
                .width(110)
                TableColumn("ID", value: \.id)
            }
            .adminCard(padding: AdminTheme.Spacing.xs)
            .padding(AdminTheme.Spacing.sm)
            .frame(minWidth: 420)

            if let org = selected {
                OrgDetailView(session: session, model: model, org: org)
                    .id(org.id)
                    .padding(.vertical, AdminTheme.Spacing.sm)
                    .frame(minWidth: 300, idealWidth: 340, maxWidth: 420)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.adminSelection, value: selection)
        .overlay { if model.isLoading && model.organizations.isEmpty { ProgressView() } }
        .searchable(text: $model.searchText, prompt: "Search organizations")
        .navigationTitle("Organizations")
        .toolbar {
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } } }
        }
        .safeAreaInset(edge: .bottom) { InlineBanner(message: model.errorMessage) }
        .animation(.adminQuick, value: model.errorMessage)
        .task { await model.load() }
    }
}

private struct OrgDetailView: View {
    let session: AdminSessionModel
    let model: OrganizationsViewModel
    let org: AdminOrgSummary

    @State private var status: AdminOrgStatus = .active
    @State private var reason = ""
    @State private var confirmation = ""
    @State private var isApplying = false

    private var needsTypedName: Bool { session.environment.requiresStrictConfirmation }
    private var canApply: Bool {
        !session.isReadOnly && !isApplying && !reason.trimmingCharacters(in: .whitespaces).isEmpty
            && status != org.status && (!needsTypedName || confirmation == org.name)
    }

    var body: some View {
        Form {
            Section("Organization") {
                LabeledContent("Name", value: org.name)
                LabeledContent("ID", value: org.id)
                LabeledContent("Status") {
                    StatusBadge(text: org.rawStatus.isEmpty ? "—" : org.rawStatus,
                                tone: org.status == .active ? .success : .neutral)
                }
                if org.status == nil && !org.rawStatus.isEmpty {
                    Text("Unrecognised status value.").font(.caption).foregroundStyle(AdminTheme.warning)
                }
            }
            Section("Change status") {
                Picker("New status", selection: $status) {
                    ForEach(AdminOrgStatus.allCases) { Text($0.storedValue).tag($0) }
                }
                TextField("Reason (audited)", text: $reason)
                if needsTypedName {
                    TextField("Type “\(org.name)” to confirm", text: $confirmation)
                }
                Button("Apply") {
                    isApplying = true
                    Task {
                        if await model.setStatus(of: org, to: status, reason: reason) {
                            reason = ""
                            confirmation = ""
                        }
                        isApplying = false
                    }
                }
                .buttonStyle(.adminPrimary)
                .disabled(!canApply)
                if session.isReadOnly {
                    Text("Read-only mode is on.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { status = org.status ?? .active }
    }
}
