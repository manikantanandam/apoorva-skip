//
//  DataBrowserView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

struct DataBrowserView: View {
    let session: AdminSessionModel
    let services: AdminServices
    let actor: AdminActor
    @State var model: DataBrowserViewModel
    @State private var selection: AdminDocument.ID?
    @State private var scopeId = ""
    @State private var collectionName = "users"

    private var selected: AdminDocument? {
        model.documents.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Scope", selection: $scopeId) {
                    Text("Top-level").tag("")
                    ForEach(model.orgs) { Text($0.name).tag($0.id) }
                }
                .onChange(of: scopeId) { _, id in
                    selection = nil
                    Task {
                        await model.select(orgId: id.isEmpty ? nil : id)
                        collectionName = model.collection
                    }
                }
                Picker("Collection", selection: $collectionName) {
                    ForEach(model.collections, id: \.self) { Text($0).tag($0) }
                }
                .onChange(of: collectionName) { _, name in
                    guard name != model.collection else { return }
                    selection = nil
                    Task { await model.select(collection: name) }
                }
                Spacer()
                Text(model.collectionPath).font(.caption.monospaced()).foregroundStyle(AdminTheme.textMuted)
            }
            .padding(8)
            .background(AdminTheme.surfaceElevated)
            Divider()
            HSplitView {
                documentList.frame(minWidth: 320)
                if let document = selected {
                    DocumentDetailView(session: session, services: services, actor: actor, document: document) {
                        await model.load()
                    }
                    .id(document.id)
                    .padding(.vertical, AdminTheme.Spacing.sm)
                    .frame(minWidth: 420, idealWidth: 520)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.adminSelection, value: selection)
        }
        .overlay { if model.isLoading && model.documents.isEmpty { ProgressView() } }
        .searchable(text: $model.searchText, prompt: "Filter loaded documents")
        .navigationTitle("Data Browser")
        .toolbar {
            ToolbarItem {
                Toggle("Only invalid", systemImage: "exclamationmark.triangle", isOn: $model.showOnlyInvalid)
                    .toggleStyle(.button)
                    .help("Show only records with missing or wrong data")
            }
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } } }
        }
        .safeAreaInset(edge: .bottom) { InlineBanner(message: model.errorMessage) }
        .animation(.adminQuick, value: model.errorMessage)
        .task {
            await model.loadOrgs()
            await model.load()
        }
    }

    private var documentList: some View {
        let issues = model.issues
        return VStack(spacing: 0) {
            Table(model.filtered, selection: $selection) {
                TableColumn("") { row in
                    if let found = issues[row.id] {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(AdminTheme.danger)
                            .help(found.summary)
                    }
                }
                .width(24)
                TableColumn("ID") { row in
                    Text(row.documentId).foregroundStyle(issues[row.id] == nil ? Color.primary : AdminTheme.danger)
                }
                TableColumn("Preview") { row in
                    Text(Self.preview(row))
                        .foregroundStyle(issues[row.id] == nil ? AdminTheme.textMuted : AdminTheme.danger)
                        .lineLimit(1)
                }
                TableColumn("") { row in
                    if row.isSoftDeleted { StatusBadge(text: "deleted", tone: .warning) }
                }
                .width(70)
            }
            HStack {
                Text("\(model.documents.count) loaded").font(.caption).foregroundStyle(AdminTheme.textMuted)
                if !issues.isEmpty {
                    Text("\(issues.count) with issues").font(.caption.bold()).foregroundStyle(AdminTheme.danger)
                }
                Spacer()
                if model.hasMore {
                    Button("Load more") { Task { await model.loadMore() } }
                        .buttonStyle(.adminSecondary)
                }
            }
            .padding(8)
        }
        .adminCard(padding: AdminTheme.Spacing.xs)
        .padding(AdminTheme.Spacing.sm)
    }

    private static func preview(_ document: AdminDocument) -> String {
        document.fieldNames.filter { $0 != "id" && $0 != "isDeleted" }.prefix(3)
            .map { "\($0): \(document.fields[$0]?.displayText ?? "")" }.joined(separator: "  ")
    }
}

private struct FieldRow: Identifiable {
    let name: String
    /// nil for a required field the document doesn't have.
    let value: AdminFieldValue?
    /// What's wrong with this field, or what a missing one should be.
    let issue: String?
    var id: String { name }
    var isMissing: Bool { value == nil }
}

struct DocumentDetailView: View {
    let session: AdminSessionModel
    let onChanged: () async -> Void
    @State private var editor: DocumentEditorViewModel
    @State private var fieldSelection: String?
    @State private var draft: FieldDraft?
    @State private var reason = ""
    @State private var confirmation = ""

    init(session: AdminSessionModel, services: AdminServices, actor: AdminActor, document: AdminDocument,
         onChanged: @escaping () async -> Void) {
        self.session = session
        self.onChanged = onChanged
        _editor = State(initialValue: DocumentEditorViewModel(service: services.data, actor: actor, document: document))
    }

    private var issues: AdminDocumentIssues { editor.document.issues }

    private var rows: [FieldRow] {
        let present = editor.document.fieldNames.map {
            FieldRow(name: $0, value: editor.document.fields[$0] ?? .null, issue: issues.fields[$0])
        }
        let missing = issues.missing.sorted { $0.key < $1.key }.map {
            FieldRow(name: $0.key, value: nil, issue: "Missing; expected \($0.value)")
        }
        return present + missing
    }

    private var selectedRow: FieldRow? { rows.first { $0.name == fieldSelection } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(editor.document.path).font(.callout.monospaced()).textSelection(.enabled)
            if editor.document.isSoftDeleted {
                StatusBadge(text: "Soft-deleted", tone: .warning)
            }
            if !issues.document.isEmpty {
                InlineBanner(message: issues.document.joined(separator: "\n"))
            }
            if !editor.suggestedFixes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Suggested fixes").font(.subheadline.bold())
                    if session.isReadOnly {
                        Text("Read-only mode is on. Turn it off with the lock button in the toolbar to apply fixes.")
                            .font(.caption).foregroundStyle(AdminTheme.warning)
                    }
                    ForEach(editor.suggestedFixes) { fix in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(fix.title).font(.callout)
                                Text(fix.detail).font(.caption).foregroundStyle(AdminTheme.textMuted)
                            }
                            Spacer()
                            Button("Review Fix…") { Task { await editor.stageFix(fix) } }
                                .buttonStyle(.adminSecondary)
                                .disabled(session.isReadOnly)
                        }
                    }
                }
                .adminCard(padding: AdminTheme.Spacing.sm)
            }
            Table(rows, selection: $fieldSelection) {
                TableColumn("Field") { row in
                    Text(row.name).foregroundStyle(row.issue == nil ? Color.primary : AdminTheme.danger)
                }
                .width(min: 100, ideal: 140)
                TableColumn("Type") { row in
                    Text(row.value?.typeName ?? "—").foregroundStyle(row.issue == nil ? AdminTheme.textMuted : AdminTheme.danger)
                }
                .width(80)
                TableColumn("Value") { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.value?.displayText ?? "(missing)").lineLimit(2)
                        if let issue = row.issue {
                            Text(issue).font(.caption).lineLimit(2)
                        }
                    }
                    .foregroundStyle(row.issue == nil ? Color.primary : AdminTheme.danger)
                }
            }
            .adminCard(padding: AdminTheme.Spacing.xs)
            HStack {
                Button("Add Field…") {
                    let name = selectedRow?.isMissing == true ? selectedRow?.name ?? "" : ""
                    draft = FieldDraft(field: name, type: .string, text: "", isNew: true)
                }
                .buttonStyle(.adminSecondary)
                Button("Edit…") {
                    if let row = selectedRow, let value = row.value { draft = FieldDraft(row: row.name, value: value) }
                }
                .buttonStyle(.adminSecondary)
                .disabled(selectedRow?.value?.isEditable != true)
                Button("Remove Field") {
                    if let row = selectedRow { Task { await editor.stageRemove(field: row.name) } }
                }
                .buttonStyle(.adminSecondary)
                .disabled(selectedRow?.value?.isEditable != true)
                Spacer()
                Button(editor.document.isSoftDeleted ? "Restore" : "Soft Delete",
                       role: editor.document.isSoftDeleted ? nil : .destructive) {
                    Task { await editor.stageSoftDelete(!editor.document.isSoftDeleted) }
                }
                .buttonStyle(editor.document.isSoftDeleted ? .adminPrimary : .adminDestructive)
            }
            .disabled(session.isReadOnly)
            if session.isReadOnly {
                Text("Read-only mode is on.").font(.caption).foregroundStyle(AdminTheme.textMuted)
            }
            InlineBanner(message: editor.errorMessage)
        }
        .padding(12)
        .animation(.adminQuick, value: editor.errorMessage)
        .sheet(item: $draft) { draft in
            FieldEditSheet(draft: draft) { field, type, text in
                Task { await editor.stageEdit(field: field, type: type, text: text) }
            }
        }
        .sheet(isPresented: Binding(get: { editor.stagedPlan != nil }, set: { if !$0 { editor.cancelStaged() } })) {
            if let plan = editor.stagedPlan {
                DiffSheet(plan: plan, requiresTypedId: session.environment.requiresStrictConfirmation,
                          reason: $reason, confirmation: $confirmation, isWorking: editor.isWorking,
                          errorMessage: editor.errorMessage) {
                    Task {
                        if await editor.commit(reason: reason) {
                            reason = ""
                            confirmation = ""
                            await onChanged()
                        }
                    }
                } onCancel: { editor.cancelStaged() }
            }
        }
    }
}

struct FieldDraft: Identifiable {
    let id = UUID()
    var field: String
    var type: AdminFieldType
    var text: String
    var isNew: Bool

    init(field: String, type: AdminFieldType, text: String, isNew: Bool) {
        self.field = field
        self.type = type
        self.text = text
        self.isNew = isNew
    }

    fileprivate init(row: String, value: AdminFieldValue) {
        self.init(field: row, type: value.type ?? .string, text: value.editableText, isNew: false)
    }
}

private struct FieldEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: FieldDraft
    let onPreview: (String, AdminFieldType, String) -> Void

    init(draft: FieldDraft, onPreview: @escaping (String, AdminFieldType, String) -> Void) {
        _draft = State(initialValue: draft)
        self.onPreview = onPreview
    }

    var body: some View {
        Form {
            TextField("Field", text: $draft.field).disabled(!draft.isNew)
            Picker("Type", selection: $draft.type) {
                ForEach(AdminFieldType.allCases) { Text($0.rawValue).tag($0) }
            }
            if draft.type != .null {
                TextEditor(text: $draft.text)
                    .font(.body.monospaced())
                    .frame(minHeight: 120)
                    .border(.separator)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.adminSecondary)
                Button("Preview Change") {
                    onPreview(draft.field, draft.type, draft.text)
                    dismiss()
                }
                .buttonStyle(.adminPrimary)
                .keyboardShortcut(.defaultAction)
                .disabled(draft.field.isEmpty)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 340)
    }
}

private struct DiffSheet: View {
    let plan: AdminEditPlan
    let requiresTypedId: Bool
    @Binding var reason: String
    @Binding var confirmation: String
    let isWorking: Bool
    let errorMessage: String?
    let onCommit: () -> Void
    let onCancel: () -> Void

    private var canCommit: Bool {
        !isWorking && !reason.trimmingCharacters(in: .whitespaces).isEmpty
            && (!requiresTypedId || confirmation == plan.document.documentId)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review change").font(.headline)
            Text(plan.documentPath).font(.caption.monospaced()).foregroundStyle(AdminTheme.textMuted)
            ForEach(plan.changes) { change in
                FieldDiffRow(field: change.field,
                             beforeText: change.before.map { "\($0.displayText) (\($0.typeName))" } ?? "(absent)",
                             afterText: change.after.map { "\($0.displayText) (\($0.typeName))" } ?? "(removed)")
            }
            if !plan.bookkeeping.isEmpty || plan.touchesServerTimestamp {
                Text("Also bumps updatedAt\(plan.touchesServerTimestamp ? " and serverUpdatedAt" : "") so the apps sync the change.")
                    .font(.caption).foregroundStyle(AdminTheme.textMuted)
            }
            TextField("Reason (audited)", text: $reason)
            if requiresTypedId {
                HStack {
                    TextField("Type “\(plan.document.documentId)” to confirm", text: $confirmation)
                    Button("Copy ID", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(plan.document.documentId, forType: .string)
                    }
                    .buttonStyle(.adminSecondary)
                    .help("Copy the document id, then paste it into the box")
                    Button("Paste") {
                        confirmation = NSPasteboard.general.string(forType: .string) ?? ""
                    }
                    .buttonStyle(.adminSecondary)
                }
            }
            InlineBanner(message: errorMessage)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(.adminSecondary)
                Button("Commit", action: onCommit)
                    .buttonStyle(.adminPrimary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCommit)
            }
        }
        .padding(20)
        .frame(minWidth: 480)
        .animation(.adminSheet, value: errorMessage)
    }
}
