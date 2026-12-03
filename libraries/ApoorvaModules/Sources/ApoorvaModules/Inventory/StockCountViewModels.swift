//
//  StockCountViewModels.swift
//  ApoorvaModules
//
//  Periodic stock count: choose a scope, count items, review what doesn't match, apply.
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository

@MainActor
@Observable
public final class StockCountViewModel {
    public enum Phase: Sendable, Equatable { case scope, counting, review }
    public enum EntryMode: Hashable, Sendable { case list, hero }

    public private(set) var phase: Phase = .scope
    public var entryMode: EntryMode = .list
    public private(set) var categories: [ItemCategory] = []
    public private(set) var session: StockCountSession?
    /// Narrows the visible rows while counting (separate from the scope that decided which items joined the session).
    public var searchText = ""
    public var currentIndex = 0
    public var isSaving = false
    public var errorMessage: String?

    private let inventoryRepository: InventoryItemRepositoryProtocol
    private let categoryRepository: any OrgCollectionRepositoryProtocol<ItemCategory>
    private let stock: StockRepositoryProtocol
    private let sessions: any OrgCollectionRepositoryProtocol<StockCountSession>
    private let actorId: String

    public init(inventoryRepository: InventoryItemRepositoryProtocol, categoryRepository: any OrgCollectionRepositoryProtocol<ItemCategory>,
                stock: StockRepositoryProtocol, sessions: any OrgCollectionRepositoryProtocol<StockCountSession>, actorId: String) {
        self.inventoryRepository = inventoryRepository
        self.categoryRepository = categoryRepository
        self.stock = stock
        self.sessions = sessions
        self.actorId = actorId
    }

    public func loadCategories() async {
        categories = ((try? await categoryRepository.all()) ?? []).filter { !$0.isDeleted }.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func start(scope: StockCountScope) async {
        let items = ((try? await inventoryRepository.getInventoryItems()) ?? []).filter { !$0.isDeleted }
        let matched: [InventoryItem]
        switch scope {
        case .all:
            matched = items
        case .category(let id, _):
            matched = items.filter { $0.categoryId == id }
        case .search(let query):
            let text = query.lowercased()
            matched = items.filter { $0.name.lowercased().contains(text) }
        }
        let number = ((try? await sessions.all()) ?? []).count + 1
        let lines = matched.sorted().map { StockCountLine(itemId: $0.id, itemName: $0.name, expectedQty: $0.currentStock) }
        let session = StockCountSession(number: number, scope: scope, lines: lines, startedBy: actorId)
        self.session = session
        phase = .counting
        try? await sessions.save(session)
    }

    public var visibleLines: [StockCountLine] {
        guard let session else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return session.lines }
        return session.lines.filter { $0.itemName.lowercased().contains(query) }
    }

    public func setCount(_ qty: Int, for itemId: String) {
        guard var session, let index = session.lines.firstIndex(where: { $0.itemId == itemId }) else { return }
        session.lines[index].countedQty = max(0, qty)
        self.session = session
        Task { try? await sessions.save(session) }
    }

    public var currentLine: StockCountLine? {
        guard let session, session.lines.indices.contains(currentIndex) else { return nil }
        return session.lines[currentIndex]
    }

    public var canGoPrevious: Bool { currentIndex > 0 }
    public var canGoNext: Bool { currentIndex + 1 < (session?.lines.count ?? 0) }

    public func goPrevious() { if canGoPrevious { currentIndex -= 1 } }
    public func goNext() { if canGoNext { currentIndex += 1 } }

    public var variance: [StockCountLine] { session?.variance ?? [] }
    public var countedCount: Int { session?.lines.filter { $0.countedQty != nil }.count ?? 0 }
    public var totalCount: Int { session?.lines.count ?? 0 }

    public func proceedToReview() { phase = .review }
    public func backToCounting() { phase = .counting }

    public var csvReport: String {
        var text = "Item,Expected,Counted,Difference\n"
        for line in variance { text += "\(line.itemName),\(line.expectedQty),\(line.countedQty ?? 0),\(line.delta ?? 0)\n" }
        return text
    }

    public func applyAndFinish() async -> Bool {
        guard let session else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            self.session = try await stock.applyStockCount(session, by: actorId)
            return true
        } catch {
            errorMessage = "Couldn't save the stock count. Try again."
            return false
        }
    }
}

@MainActor
@Observable
public final class StockCountHistoryViewModel {
    public private(set) var sessions: [StockCountSession] = []

    private let repository: any OrgCollectionRepositoryProtocol<StockCountSession>

    public init(repository: any OrgCollectionRepositoryProtocol<StockCountSession>) {
        self.repository = repository
    }

    public func load() async {
        sessions = ((try? await repository.all()) ?? []).filter { !$0.isDeleted }.sorted { $0.startedAt > $1.startedAt }
    }
}
