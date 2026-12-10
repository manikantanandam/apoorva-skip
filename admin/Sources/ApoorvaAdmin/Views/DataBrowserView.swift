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
                Text(model.collectionPath).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            .padding(8)
            Divider()
            HSplitView {
                documentList.frame(minWidth: 320)
                if let document = selected {
                    DocumentDetailView(session: session, services: services, actor: actor, document: document) {
                        await model.load()
                    }
                    .id(document.id)
                    .frame(minWidth: 420, idealWidth: 520)
                }
            }
        }
        .overlay { if model.isLoading && model.documents.isEmpty { ProgressView() } }
        .searchable(text: $model.searchText, prompt: "Filter loaded documents")
        .navigationTitle("Data Browser")
        .toolbar {
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } } }
        }
        .safeAreaInset(edge: .bottom) { ErrorBanner(message: model.errorMessage) }
        .task {
            await model.loadOrgs()
            await model.load()
        }
    }

    private var documentList: some View {
        VStack(spacing: 0) {
            Table(model.filtered, selection: $selection) {
                TableColumn("ID", value: \.documentId)
                TableColumn("Preview") { Text(Self.preview($0)).foregroundStyle(.secondary).lineLimit(1) }
                TableColumn("") { Text($0.isSoftDeleted ? "deleted" : "").foregroundStyle(.orange) }
                    .width(56)
            }
            HStack {
                Text("\(model.documents.count) loaded").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if model.hasMore {
                    Button("Load more") { Task { await model.loadMore() } }
                }
            }
            .padding(8)
        }
    }

    private static func preview(_ document: AdminDocument) -> String {
        document.fieldNames.filter { $0 != "id" && $0 != "isDeleted" }.prefix(3)
            .map { "\($0): \(document.fields[$0]?.displayText ?? "")" }.joined(separator: "  ")
    }
}

private struct FieldRow: Identifiable {
    let name: String
    let value: AdminFieldValue
    var id: String { name }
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

    private var rows: [FieldRow] {
        editor.document.fieldNames.map { FieldRow(name: $0, value: editor.document.fields[$0] ?? .null) }
    }

    private var selectedRow: FieldRow? { rows.first { $0.name == fieldSelection } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(editor.document.path).font(.callout.monospaced()).textSelection(.enabled)
            if editor.document.isSoftDeleted {
                Label("Soft-deleted", systemImage: "trash").foregroundStyle(.orange)
            }
            Table(rows, selection: $fieldSelection) {
                TableColumn("Field", value: \.name)
                    .width(min: 100, ideal: 140)
                TableColumn("Type") { Text($0.value.typeName).foregroundStyle(.secondary) }
                    .width(80)
                TableColumn("Value") { Text($0.value.displayText).lineLimit(2) }
            }
            HStack {
                Button("Add Field…") { draft = FieldDraft(field: "", type: .string, text: "", isNew: true) }
                Button("Edit…") {
                    if let row = selectedRow { draft = FieldDraft(row: row.name, value: row.value) }
                }
                .disabled(selectedRow == nil || selectedRow?.value.isEditable == false)
                Button("Remove Field") {
                    if let row = selectedRow { Task { await editor.stageRemove(field: row.name) } }
                }
                .disabled(selectedRow == nil || selectedRow?.value.isEditable == false)
                Spacer()
                Button(editor.document.isSoftDeleted ? "Restore" : "Soft Delete",
                       role: editor.document.isSoftDeleted ? nil : .destructive) {
                    Task { await editor.stageSoftDelete(!editor.document.isSoftDeleted) }
                }
            }
            .disabled(session.isReadOnly)
            if session.isReadOnly {
                Text("Read-only mode is on.").font(.caption).foregroundStyle(.secondary)
            }
            ErrorBanner(message: editor.errorMessage)
        }
        .padding(12)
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
                Button("Preview Change") {
                    onPreview(draft.field, draft.type, draft.text)
                    dismiss()
                }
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
            Text(plan.documentPath).font(.caption.monospaced()).foregroundStyle(.secondary)
            ForEach(plan.changes) { change in
                VStack(alignment: .leading, spacing: 2) {
                    Text(change.field).bold()
                    Text("− \(change.before.map { "\($0.displayText)  (\($0.typeName))" } ?? "(absent)")")
                        .foregroundStyle(.red)
                    Text("+ \(change.after.map { "\($0.displayText)  (\($0.typeName))" } ?? "(removed)")")
                        .foregroundStyle(.green)
                }
                .font(.callout.monospaced())
            }
            if !plan.bookkeeping.isEmpty || plan.touchesServerTimestamp {
                Text("Also bumps updatedAt\(plan.touchesServerTimestamp ? " and serverUpdatedAt" : "") so the apps sync the change.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Reason (audited)", text: $reason)
            if requiresTypedId {
                TextField("Type “\(plan.document.documentId)” to confirm", text: $confirmation)
            }
            ErrorBanner(message: errorMessage)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Commit", action: onCommit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCommit)
            }
        }
        .padding(20)
        .frame(minWidth: 480)
    }
}
