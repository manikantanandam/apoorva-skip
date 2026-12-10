//
//  MigrationsView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

struct MigrationsView: View {
    let session: AdminSessionModel
    @State var model: MigrationsViewModel
    @State private var reason = ""
    @State private var confirmation = ""
    @State private var rollbackTarget: AdminBackupSummary?

    private static let confirmWord = "MIGRATE"
    private var needsTypedConfirmation: Bool { session.environment.requiresStrictConfirmation }

    var body: some View {
        Form {
            Section("What to run") {
                Picker("Migration", selection: $model.kind) {
                    ForEach(AdminMigrationKind.allCases) { Text($0.rawValue).tag($0) }
                }
                TextField("Field", text: $model.field)
                if model.kind == .backfillField {
                    Picker("Value type", selection: $model.valueType) {
                        ForEach(AdminFieldType.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if model.valueType != .null {
                        TextField("Value", text: $model.valueText)
                    }
                }
                Text(model.kind == .legacyDate
                     ? "Turns text like “31 March 2026 at 19:53:12 UTC+05:30” (or ISO 8601) into a Timestamp. Numbers are left alone."
                     : "Adds the field with this value only where it is missing. Existing values are never overwritten.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Where") {
                Picker("Scope", selection: $model.scopeKind) {
                    ForEach(AdminScopeKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .onChange(of: model.scopeKind) { _, _ in model.scopeChanged() }
                if model.scopeKind == .oneOrg {
                    Picker("Organization", selection: $model.orgId) {
                        Text("Choose…").tag("")
                        ForEach(model.orgs) { Text($0.name).tag($0.id) }
                    }
                }
                Picker("Collection", selection: $model.collection) {
                    ForEach(model.collections, id: \.self) { Text($0).tag($0) }
                }
                Stepper("Read at most \(model.maxDocuments) documents", value: $model.maxDocuments,
                        in: 500...50_000, step: 500)
            }
            Section("Dry run") { phaseView }
            ErrorBanner(message: model.errorMessage)
            Section("Backups") { backupsView }
        }
        .formStyle(.grouped)
        .navigationTitle("Migrations")
        .task { await model.load() }
        .sheet(item: $rollbackTarget) { backup in
            RollbackSheet(backup: backup, requiresTypedConfirmation: needsTypedConfirmation) { reason in
                model.rollback(backup, reason: reason)
            }
        }
    }

    @ViewBuilder
    private var phaseView: some View {
        switch model.phase {
        case .idle:
            Button("Scan (dry run)") { model.scan() }
            Text("Reads documents and shows what would change. Nothing is written.")
                .font(.caption).foregroundStyle(.secondary)
        case .scanning(let scanned):
            HStack {
                ProgressView().controlSize(.small)
                Text("Scanned \(scanned) documents…")
                Spacer()
                Button("Cancel") { model.cancel() }
            }
        case .ready(let report):
            readyView(report)
        case .applying(let progress):
            ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
            HStack {
                Text("\(progress.done) of \(progress.total)")
                Spacer()
                Button("Stop") { model.cancel() }
            }
        case .finished(let run):
            Label("\(run.applied) applied · \(run.skipped) skipped · \(run.failed) failed"
                  + (run.wasCancelled ? " · stopped early" : ""), systemImage: "checkmark.circle")
            if run.skipped > 0 || run.wasCancelled {
                Text("Scan again to pick up what's left.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Done") { model.reset() }
        }
    }

    @ViewBuilder
    private func readyView(_ report: AdminMigrationReport) -> some View {
        Text("\(report.affected) of \(report.scanned) documents would change.").bold()
        if report.isCapped {
            Text("Stopped at the \(model.maxDocuments)-document limit; more may need fixing.")
                .font(.caption).foregroundStyle(.orange)
        }
        if report.items.isEmpty {
            Text("Nothing to do — already clean.").foregroundStyle(.secondary)
            Button("Done") { model.reset() }
        } else {
            ForEach(report.items.prefix(20)) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.path).font(.caption.monospaced()).textSelection(.enabled)
                    ForEach(item.changes) { change in
                        Text("\(change.field): \(change.before?.displayText ?? "(absent)") → \(change.after?.displayText ?? "(removed)")")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            if report.items.count > 20 {
                Text("…and \(report.items.count - 20) more").font(.caption).foregroundStyle(.secondary)
            }
            TextField("Reason (audited)", text: $reason)
            if needsTypedConfirmation {
                TextField("Type \(Self.confirmWord) to confirm", text: $confirmation)
            }
            HStack {
                Button("Discard") { model.reset() }
                Spacer()
                Button("Apply to \(report.affected) documents") {
                    model.apply(reason: reason)
                    reason = ""
                    confirmation = ""
                }
                .keyboardShortcut(.defaultAction)
                .disabled(session.isReadOnly || reason.trimmingCharacters(in: .whitespaces).isEmpty
                          || (needsTypedConfirmation && confirmation != Self.confirmWord))
            }
            if session.isReadOnly {
                Text("Read-only mode is on.").font(.caption).foregroundStyle(.secondary)
            }
            Text("A backup of every affected document is saved first, and the run can be rolled back below.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var backupsView: some View {
        if model.backups.isEmpty {
            Text("No runs yet.").foregroundStyle(.secondary)
        } else {
            ForEach(model.backups) { backup in
                HStack {
                    VStack(alignment: .leading) {
                        Text(backup.title)
                        Text("\(backup.scope) · \(backup.documentCount) docs · \(backup.actorName) · "
                             + backup.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if backup.isRolledBack {
                        Text("Rolled back").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("Roll Back…") { rollbackTarget = backup }
                            .disabled(session.isReadOnly || model.isBusy)
                    }
                }
            }
        }
    }
}

private struct RollbackSheet: View {
    @Environment(\.dismiss) private var dismiss
    let backup: AdminBackupSummary
    let requiresTypedConfirmation: Bool
    let onConfirm: (String) -> Void
    @State private var reason = ""
    @State private var confirmation = ""

    private var canConfirm: Bool {
        !reason.trimmingCharacters(in: .whitespaces).isEmpty && (!requiresTypedConfirmation || confirmation == "ROLLBACK")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Roll back “\(backup.title)”").font(.headline)
            Text("Restores \(backup.documentCount) documents to how they were before this run. A document edited since the run is left alone.")
                .font(.callout).foregroundStyle(.secondary)
            TextField("Reason (audited)", text: $reason)
            if requiresTypedConfirmation {
                TextField("Type ROLLBACK to confirm", text: $confirmation)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Roll Back", role: .destructive) {
                    onConfirm(reason)
                    dismiss()
                }
                .disabled(!canConfirm)
            }
        }
        .padding(20)
        .frame(minWidth: 460)
    }
}
