//
//  FlagOverridesView.swift
//  ApoorvaFeatureFlags
//

import SwiftUI
import ManiSwiftUIComponents

struct FlagOverridesView: View {
    @State var viewModel: FlagOverridesViewModel
    @State var selectedObjectRowID: String?

    init(viewModel: FlagOverridesViewModel) {
        self.viewModel = viewModel
    }

    var body: some View {
        List {
            Section {
                ForEach(viewModel.remoteConfigRows) { row in
                    RemoteConfigKeyRow(row: row, viewModel: viewModel, selectedObjectRowID: $selectedObjectRowID)
                }
                Button("Fetch now") {
                    Task { await viewModel.fetchRemoteConfigNow() }
                }
                Button("Reset Remote Config overrides", role: .destructive) {
                    viewModel.resetRemoteConfigOverrides()
                }
            } header: {
                Text("Remote Config")
            } footer: {
                Text("Overrides existing flags only (local, never synced). Flags are added in code and the Firebase console.")
            }
        }
        .navigationTitle("Feature flags")
        .navigationDestination(item: $selectedObjectRowID) { rowID in
            RemoteConfigJSONDetailView(rowID: rowID, viewModel: viewModel)
        }
    }
}

struct OverriddenBadge: View {
    var body: some View {
        Text("Overridden")
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.orange.opacity(0.2))
            .foregroundStyle(.orange)
            .clipShape(Capsule())
    }
}

/// One Remote Config key: its live remote value, an editable override, and an "Overridden" indicator.
/// The edit control itself varies by `row.kind` — see the per-kind subviews below. An object-kind row
/// hides its raw JSON here (it can run to several lines) behind a chevron that pushes to
/// `RemoteConfigJSONDetailView`; its per-field controls stay inline.
struct RemoteConfigKeyRow: View {
    let row: RemoteConfigRowDisplay
    let viewModel: FlagOverridesViewModel
    @Binding var selectedObjectRowID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if row.kind == .object {
                Button {
                    selectedObjectRowID = row.id
                } label: {
                    HStack {
                        Text(row.title)
                            .foregroundStyle(.primary)
                        if row.isOverridden {
                            OverriddenBadge()
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            } else {
                HStack {
                    Text(row.title)
                    if row.isOverridden {
                        OverriddenBadge()
                    }
                }
                Text(row.isFromRemote ? "Remote: \(row.remoteDisplayValue)" : "Default: \(row.remoteDisplayValue) (not in Firebase)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            switch row.kind {
            case .bool:
                BoolOverrideControl(row: row, viewModel: viewModel)
            case .string, .number:
                TextOverrideControl(row: row, viewModel: viewModel)
            case .object:
                ForEach(row.fields) { field in
                    ObjectFieldControl(row: row, field: field, viewModel: viewModel)
                }
            }
        }
        .swipeActions {
            if row.isOverridden {
                Button("Clear override", role: .destructive) {
                    viewModel.setRemoteConfigOverride(row.id, value: nil)
                }
            }
        }
    }
}

/// Read-only JSON view for an object-kind row, reached from its chevron in the main list.
struct RemoteConfigJSONDetailView: View {
    let rowID: String
    let viewModel: FlagOverridesViewModel

    private var row: RemoteConfigRowDisplay? {
        viewModel.remoteConfigRows.first { $0.id == rowID }
    }

    var body: some View {
        List {
            if let row {
                Section {
                    Text(FlagOverridesViewModel.prettyJSON(row.remoteDisplayValue))
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                } header: {
                    Text(row.isFromRemote ? "Remote" : "Default (not in Firebase)")
                } footer: {
                    if row.isOverridden {
                        Text("A local override is active (see the per-field toggles on the previous screen). This is what Firebase/the compiled default is actually serving.")
                    }
                }
            }
        }
        .navigationTitle(row?.title ?? "")
    }
}

struct BoolOverrideControl: View {
    let row: RemoteConfigRowDisplay
    let viewModel: FlagOverridesViewModel

    var body: some View {
        Toggle("Override", isOn: Binding(
            get: { row.effectiveDisplayValue == "On" },
            set: { viewModel.setRemoteConfigOverride(row.id, value: $0 ? "true" : "false") }
        ))
    }
}

/// One editable field inside an object-kind row: a toggle for a bool field, a text field otherwise.
/// Only the value is editable — the field's key is shown as a fixed label.
struct ObjectFieldControl: View {
    let row: RemoteConfigRowDisplay
    let field: RemoteConfigFieldDisplay
    let viewModel: FlagOverridesViewModel

    var body: some View {
        if field.isBool {
            Toggle(field.title, isOn: Binding(
                get: { field.displayValue == "On" },
                set: { viewModel.setBoolField(for: row, fieldKey: field.id, value: $0) }
            ))
        } else {
            ObjectFieldTextControl(row: row, field: field, viewModel: viewModel)
        }
    }
}

struct ObjectFieldTextControl: View {
    let row: RemoteConfigRowDisplay
    let field: RemoteConfigFieldDisplay
    let viewModel: FlagOverridesViewModel
    @State var text: String = ""
    @State var invalidEntry = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(field.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(field.title, text: $text)
                    .autocorrectionDisabled()
                    .onAppear { text = field.displayValue }
                Button("Set") {
                    invalidEntry = !viewModel.setTextField(for: row, fieldKey: field.id, rawValue: text)
                }
            }
            if invalidEntry {
                Text("Invalid value for this field")
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
    }
}

struct TextOverrideControl: View {
    let row: RemoteConfigRowDisplay
    let viewModel: FlagOverridesViewModel
    @State var text: String = ""
    @State var invalidEntry = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                TextField("Override value", text: $text)
                    .autocorrectionDisabled()
                    .onAppear { text = row.overrideValue ?? row.remoteDisplayValue }
                Button("Set") {
                    invalidEntry = !viewModel.setRemoteConfigOverride(for: row, rawValue: text)
                }
            }
            if invalidEntry {
                Text("Invalid value for this key's type")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }
}

