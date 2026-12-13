//
//  StockCountViewModels.swift
//  ApoorvaModules
//
//  Periodic stock count: choose a scope, count items, review what doesn't match, finish into a report.
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository
import ApoorvaServices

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
    private let analyticsService: AnalyticsServicing

    public init(inventoryRepository: InventoryItemRepositoryProtocol, categoryRepository: any OrgCollectionRepositoryProtocol<ItemCategory>,
                stock: StockRepositoryProtocol, sessions: any OrgCollectionRepositoryProtocol<StockCountSession>, actorId: String,
                analyticsService: AnalyticsServicing = NoOpAnalyticsService()) {
        self.analyticsService = analyticsService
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

    /// Continues a paused count, or reopens a finished one for editing. Counts are saved as they're entered, so nothing else is needed to pause.
    public func resume(sessionId: String) async {
        guard var loaded = try? await sessions.get(id: sessionId) else {
            errorMessage = "Couldn't open this stock count."
            return
        }
        if loaded.locked {
            loaded.locked = false
            loaded.completedAt = nil
            loaded.completedBy = nil
            loaded.updatedAt = Date()
            try? await sessions.save(loaded)
        }
        session = loaded
        currentIndex = 0
        phase = .counting
    }

    public var visibleLines: [StockCountLine] {
        guard let session else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return session.lines }
        return session.lines.filter { $0.itemName.lowercased().contains(query) }
    }

    /// nil clears the count, so an item stays "not counted" until the user enters a number.
    public func setCount(_ qty: Int?, for itemId: String) {
        guard var session, let index = session.lines.firstIndex(where: { $0.itemId == itemId }),
              !session.lines[index].isAdjusted else { return }  // Already applied to stock; its count is final.
        session.lines[index].countedQty = qty.map { max(0, $0) }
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

    /// Locks the count and saves the report. Stock is not changed; that's done from the report screen.
    public func finish() async -> String? {
        guard let session else { return nil }
        isSaving = true
        defer { isSaving = false }
        do {
            let finished = try await stock.finishStockCount(session, by: actorId)
            self.session = finished
            let counted = finished.lines.filter { $0.countedQty != nil }
            analyticsService.log(.stockCountFinished(lineCount: finished.lines.count, countedLines: counted.count,
                                                     varianceCount: counted.filter { ($0.delta ?? 0) != 0 }.count))
            return finished.id
        } catch {
            reportFailure("stockCount.save", error)
            errorMessage = "Couldn't save the stock count. Try again."
            return nil
        }
    }
}

@MainActor
@Observable
public final class StockCountReportViewModel {
    public private(set) var session: StockCountSession?
    public private(set) var isSaving = false
    public var errorMessage: String?

    private let sessionId: String
    private let sessions: any OrgCollectionRepositoryProtocol<StockCountSession>
    private let stock: StockRepositoryProtocol
    private let actorId: String
    private let analyticsService: AnalyticsServicing

    public init(sessionId: String, sessions: any OrgCollectionRepositoryProtocol<StockCountSession>, stock: StockRepositoryProtocol, actorId: String,
                analyticsService: AnalyticsServicing = NoOpAnalyticsService()) {
        self.analyticsService = analyticsService
        self.sessionId = sessionId
        self.sessions = sessions
        self.stock = stock
        self.actorId = actorId
    }

    public func load() async {
        session = try? await sessions.get(id: sessionId)
    }

    public func adjust(itemId: String) async { await apply(itemIds: [itemId]) }
    public func adjustAll() async { await apply(itemIds: nil) }

    private func apply(itemIds: [String]?) async {
        guard let session else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            self.session = try await stock.adjustFromStockCount(session, itemIds: itemIds, by: actorId)
            analyticsService.log(.stockAdjusted(scope: itemIds == nil ? "all" : "item", lineCount: itemIds?.count ?? session.lines.count))
            errorMessage = nil
        } catch {
            reportFailure("stockCount.adjust", error)
            errorMessage = "Couldn't adjust stock. Try again."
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
