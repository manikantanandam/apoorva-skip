//
//  AuditLogView.swift
//  ApoorvaAdmin
//

import SwiftUI
import ApoorvaAdminCore

struct AuditLogView: View {
    @State var model: AuditLogViewModel
    @State private var selection: AdminAuditEvent.ID?

    private var selected: AdminAuditEvent? {
        model.events.first { $0.id == selection }
    }

    var body: some View {
        HSplitView {
            Table(model.filtered, selection: $selection) {
                TableColumn("When") { event in
                    Text(event.createdAt?.formatted(date: .abbreviated, time: .standard) ?? "—")
                }
                .width(160)
                TableColumn("Actor", value: \.actorName)
                    .width(120)
                TableColumn("Summary", value: \.summary)
                TableColumn("Action", value: \.action)
                    .width(100)
            }
            .frame(minWidth: 460)

            if let event = selected {
                Form {
                    LabeledContent("Summary", value: event.summary)
                    LabeledContent("Actor", value: "\(event.actorName) (\(event.actorId))")
                    LabeledContent("Target", value: event.target)
                    LabeledContent("Reason", value: event.reason)
                    LabeledContent("Before", value: Self.text(event.before))
                    LabeledContent("After", value: Self.text(event.after))
                }
                .formStyle(.grouped)
                .frame(minWidth: 300, idealWidth: 340, maxWidth: 420)
            }
        }
        .overlay { if model.isLoading && model.events.isEmpty { ProgressView() } }
        .searchable(text: $model.searchText, prompt: "Search audit log")
        .navigationTitle("Audit Log")
        .toolbar {
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } } }
        }
        .safeAreaInset(edge: .bottom) { ErrorBanner(message: model.errorMessage) }
        .task { await model.load() }
    }

    private static func text(_ values: [String: String]) -> String {
        values.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
    }
}
