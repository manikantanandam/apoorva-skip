//
//  DataViewModels.swift
//  ApoorvaAdminCore
//

import Foundation
import Observation

/// Picks a collection (top-level, or one under an org) and pages through its documents.
@MainActor
@Observable
public final class DataBrowserViewModel {
    public static let pageSize = 100

    public private(set) var orgs: [AdminOrgSummary] = []
    /// nil browses the top-level collections.
    public private(set) var selectedOrgId: String?
    public private(set) var collection = "users"
    public private(set) var documents: [AdminDocument] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    /// True when the last page came back full, so more may exist.
    public private(set) var hasMore = false
    public var searchText = ""
    public var showOnlyInvalid = false

    @ObservationIgnored private let data: AdminDataService
    @ObservationIgnored private let orgService: AdminOrgService
    @ObservationIgnored private var limit = DataBrowserViewModel.pageSize

    public init(data: AdminDataService, orgService: AdminOrgService) {
        self.data = data
        self.orgService = orgService
    }

    public var collections: [String] {
        selectedOrgId == nil ? AdminDataService.topLevelCollections : AdminDataService.orgCollections
    }

    public var collectionPath: String {
        selectedOrgId.map { "organizations/\($0)/\(collection)" } ?? collection
    }

    /// Problems per document id, for the loaded page. Documents with no problems have no entry.
    public var issues: [String: AdminDocumentIssues] {
        documents.reduce(into: [:]) { result, document in
            let found = document.issues
            if !found.isValid { result[document.id] = found }
        }
    }

    public var invalidCount: Int { documents.filter { !$0.issues.isValid }.count }

    public var filtered: [AdminDocument] {
        let candidates = showOnlyInvalid ? documents.filter { !$0.issues.isValid } : documents
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return candidates }
        return candidates.filter { document in
            document.documentId.localizedCaseInsensitiveContains(query)
                || document.fields.values.contains { $0.displayText.localizedCaseInsensitiveContains(query) }
        }
    }

    public func loadOrgs() async {
        do {
            orgs = try await orgService.listOrganizations()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func select(orgId: String?) async {
        selectedOrgId = orgId
        collection = collections.first ?? ""
        await load()
    }

    public func select(collection: String) async {
        self.collection = collection
        await load()
    }

    public func load() async {
        limit = Self.pageSize
        await fetch()
    }

    public func loadMore() async {
        limit += Self.pageSize
        await fetch()
    }

    private func fetch() async {
        isLoading = true
        defer { isLoading = false }
        do {
            documents = try await data.listDocuments(collection: collectionPath, limit: limit)
            hasMore = documents.count >= limit
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Edits one document through plan → diff → reason → commit, and soft-delete/restore.
@MainActor
@Observable
public final class DocumentEditorViewModel {
    public private(set) var document: AdminDocument
    /// The diff waiting for confirmation; nothing is written until `commit`.
    public private(set) var stagedPlan: AdminEditPlan?
    public private(set) var errorMessage: String?
    public private(set) var isWorking = false

    @ObservationIgnored private let service: AdminDataService
    @ObservationIgnored private let actor: AdminActor
    @ObservationIgnored private var stagedAction = "data.edit"

    public init(service: AdminDataService, actor: AdminActor, document: AdminDocument) {
        self.service = service
        self.actor = actor
        self.document = document
    }

    public func stageEdit(field: String, type: AdminFieldType, text: String) async {
        do {
            let value = try AdminFieldValue.parse(text, as: type)
            await stage([AdminFieldEdit(field: field, value: value)], action: "data.edit")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func stageRemove(field: String) async {
        await stage([AdminFieldEdit(field: field, value: nil)], action: "data.removeField")
    }

    public var suggestedFixes: [AdminSuggestedFix] { AdminDocumentRepair.suggestions(for: document) }

    public func stageFix(_ fix: AdminSuggestedFix) async {
        await stage(fix.edits, action: "data.repair")
    }

    public func stageSoftDelete(_ deleted: Bool) async {
        await stage([AdminFieldEdit(field: "isDeleted", value: .bool(deleted))],
                    action: deleted ? "data.softDelete" : "data.restore")
    }

    public func cancelStaged() {
        stagedPlan = nil
    }

    /// Returns whether the write went through.
    public func commit(reason: String) async -> Bool {
        guard let plan = stagedPlan else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            try await service.apply(plan, reason: reason, actor: actor, action: stagedAction)
            stagedPlan = nil
            errorMessage = nil
            await refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    public func refresh() async {
        do {
            if let fresh = try await service.document(path: document.path) { document = fresh }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stage(_ edits: [AdminFieldEdit], action: String) async {
        do {
            stagedPlan = try await service.plan(documentPath: document.path, edits: edits)
            stagedAction = action
            errorMessage = nil
        } catch {
            stagedPlan = nil
            errorMessage = error.localizedDescription
        }
    }
}
