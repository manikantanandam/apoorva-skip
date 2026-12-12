//
//  StockCountView.swift
//  ApoorvaModules
//
//  Stock count: scope (73-menu) · counting · review.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

public struct StockCountView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: StockCountViewModel
    @State var selectedCategoryId: String?
    @State var scopeSearchText = ""
    @State var heroText = ""
    private let resumeSessionId: String?
    private let onFinished: (String) -> Void
    private let onPause: () -> Void

    public init(viewModel: StockCountViewModel, resumeSessionId: String? = nil, onPause: @escaping () -> Void = {},
                onFinished: @escaping (String) -> Void) {
        self.viewModel = viewModel
        self.resumeSessionId = resumeSessionId
        self.onPause = onPause
        self.onFinished = onFinished
    }

    public var body: some View {
        Group {
            switch viewModel.phase {
            case .scope: scopeBody
            case .counting: countingBody
            case .review: reviewBody
            }
        }
        .navigationTitle("Stock count")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadCategories()
            if let resumeSessionId, viewModel.session == nil { await viewModel.resume(sessionId: resumeSessionId) }
        }
        .onChange(of: viewModel.currentIndex) { _, _ in resetHeroText() }
        .onChange(of: viewModel.phase) { _, phase in if phase == .counting { resetHeroText() } }
    }

    private func resetHeroText() {
        heroText = viewModel.currentLine?.countedQty.map { String($0) } ?? ""
    }

    private func commitHero() {
        guard let line = viewModel.currentLine else { return }
        viewModel.setCount(Int(heroText), for: line.itemId)
    }

    @ViewBuilder private var scopeBody: some View {
        ScreenScroll {
            ScreenSubtitle(text: "Choose what to count")
            ManiSearchField(text: $scopeSearchText, placeholder: "Search items (optional)")
            FlowLayout {
                ManiChip("All items", isSelected: selectedCategoryId == nil) { selectedCategoryId = nil }
                ForEach(viewModel.categories) { category in
                    ManiChip(category.name, isSelected: selectedCategoryId == category.id) { selectedCategoryId = category.id }
                }
            }
        } bottom: {
            ManiButton("Start count") {
                let query = scopeSearchText.trimmingCharacters(in: .whitespaces)
                let scope: StockCountScope
                if let id = selectedCategoryId, let name = viewModel.categories.first(where: { $0.id == id })?.name {
                    scope = .category(id: id, name: name)
                } else if !query.isEmpty {
                    scope = .search(query: query)
                } else {
                    scope = .all
                }
                Task { await viewModel.start(scope: scope) }
            }
        }
    }

    @ViewBuilder private var countingBody: some View {
        ScreenScroll {
            ScreenSubtitle(text: "\(viewModel.countedCount)/\(viewModel.totalCount) counted · \(viewModel.variance.count) mismatched")
            ManiSegmentedControl(selection: $viewModel.entryMode, options: [(StockCountViewModel.EntryMode.list, "List"), (.hero, "One at a time")])
            switch viewModel.entryMode {
            case .list: listEntry
            case .hero: heroEntry
            }
        } bottom: {
            VStack(spacing: ManiSpacing.sm) {
                ManiButton("Review", isEnabled: viewModel.countedCount > 0) { viewModel.proceedToReview() }
                ManiButton("Save & pause", kind: .outline) {
                    commitHero()
                    onPause()
                }
            }
        }
    }

    @ViewBuilder private var listEntry: some View {
        ManiSearchField(text: $viewModel.searchText, placeholder: "Find an item")
        if viewModel.visibleLines.isEmpty {
            ManiEmptyState(icon: .box, title: "No items in this scope")
        } else {
            RowsCard {
                ForEach(viewModel.visibleLines) { line in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.itemName).font(theme.typography.body.weight(.medium))
                            Text(line.isAdjusted ? "System: \(line.expectedQty) · Adjusted" : "System: \(line.expectedQty)")
                                .font(theme.typography.secondary).foregroundStyle(theme.base.textSecondary)
                        }
                        Spacer()
                        ManiInputField(label: "", text: Binding(get: { line.countedQty.map { String($0) } ?? "" },
                                                                 set: { viewModel.setCount(Int($0.filter(\.isNumber).prefix(6)), for: line.itemId) }),
                                       placeholder: "Count", keyboard: .number)
                            .frame(width: 110)
                            .disabled(line.isAdjusted)
                    }
                }
            }
        }
    }

    @ViewBuilder private var heroEntry: some View {
        if let line = viewModel.currentLine {
            ScreenSubtitle(text: "\(line.itemName) · system \(line.expectedQty)")
            ManiHeroAmount(heroText.isEmpty ? "–" : heroText, caption: "item \(viewModel.currentIndex + 1) of \(viewModel.totalCount)")
            ManiKeypad(showsDecimal: false) { key in heroText = key.apply(to: heroText, maxDecimals: 0, maxLength: 6) }
            HStack(spacing: ManiSpacing.sm) {
                ManiButton("Previous", kind: .outline, isEnabled: viewModel.canGoPrevious) {
                    commitHero()
                    viewModel.goPrevious()
                }
                ManiButton(viewModel.canGoNext ? "Next" : "Done to review") {
                    commitHero()
                    if viewModel.canGoNext { viewModel.goNext() } else { viewModel.proceedToReview() }
                }
            }
        } else {
            ManiEmptyState(icon: .box, title: "Nothing to count", message: "This scope has no items.")
        }
    }

    @ViewBuilder private var reviewBody: some View {
        ScreenScroll {
            ScreenSubtitle(text: viewModel.variance.isEmpty ? "Everything matches" : "\(viewModel.variance.count) items don't match")
            ManiNote("Finishing creates a report only. Stock isn't changed until you adjust it from the report.", kind: .info)
            if viewModel.variance.isEmpty {
                ManiEmptyState(icon: .checkCircle, title: "No adjustments needed")
            } else {
                RowsCard {
                    ForEach(viewModel.variance) { line in
                        let delta = line.delta ?? 0
                        ManiListRow(title: line.itemName, subtitle: "System \(line.expectedQty) · Counted \(line.countedQty ?? 0)",
                                    value: delta > 0 ? "+\(delta)" : "\(delta)", status: (delta > 0 ? "Over" : "Short", delta > 0 ? .success : .error))
                    }
                }
            }
            #if !os(Android)  // ShareLink with SharePreview isn't available in SkipSwiftUI.
            if let session = viewModel.session {
                ShareLink(item: session.csvReport, preview: SharePreview("stock-count-\(session.number).csv")) {
                    Text("Export CSV").frame(maxWidth: .infinity, minHeight: ManiTouchTarget.minimum)
                }
            }
            #endif
            if let error = viewModel.errorMessage { ManiNote(error, kind: .error) }
        } bottom: {
            VStack(spacing: ManiSpacing.sm) {
                ManiButton("Finish & create report", isLoading: viewModel.isSaving) {
                    Task { if let id = await viewModel.finish() { onFinished(id) } }
                }
                ManiButton("Back to counting", kind: .outline) { viewModel.backToCounting() }
            }
        }
    }
}

public struct StockCountReportView: View {
    @Bindable var viewModel: StockCountReportViewModel
    private let canAdjust: Bool
    private let onEdit: (String) -> Void

    public init(viewModel: StockCountReportViewModel, canAdjust: Bool = true, onEdit: @escaping (String) -> Void = { _ in }) {
        self.viewModel = viewModel
        self.canAdjust = canAdjust
        self.onEdit = onEdit
    }

    public var body: some View {
        ScreenScroll {
            if let session = viewModel.session {
                ScreenSubtitle(text: "\(session.scope.title) · \(session.variance.count) mismatched · \(session.pendingAdjustments.count) not adjusted")
                if session.variance.isEmpty {
                    ManiEmptyState(icon: .checkCircle, title: "Everything matched", message: "No adjustments needed.")
                } else {
                    RowsCard {
                        ForEach(session.variance) { line in
                            let delta = line.delta ?? 0
                            HStack {
                                ManiListRow(title: line.itemName, subtitle: "System \(line.expectedQty) · Counted \(line.countedQty ?? 0)",
                                            value: delta > 0 ? "+\(delta)" : "\(delta)",
                                            status: line.isAdjusted ? ("Adjusted", .success) : (delta > 0 ? "Over" : "Short", delta > 0 ? .warning : .error))
                                if canAdjust && session.locked && !line.isAdjusted {
                                    Button("Adjust") { Task { await viewModel.adjust(itemId: line.itemId) } }
                                        .disabled(viewModel.isSaving)
                                }
                            }
                        }
                    }
                }
                #if !os(Android)  // ShareLink with SharePreview isn't available in SkipSwiftUI.
                ShareLink(item: session.csvReport, preview: SharePreview("stock-count-\(session.number).csv")) {
                    Text("Export CSV").frame(maxWidth: .infinity, minHeight: ManiTouchTarget.minimum)
                }
                #endif
                if let error = viewModel.errorMessage { ManiNote(error, kind: .error) }
            }
        } bottom: {
            if let session = viewModel.session, session.locked {
                VStack(spacing: ManiSpacing.sm) {
                    if canAdjust, !session.pendingAdjustments.isEmpty {
                        ManiButton("Adjust all (\(session.pendingAdjustments.count))", isLoading: viewModel.isSaving) {
                            Task { await viewModel.adjustAll() }
                        }
                    }
                    ManiButton("Edit count", kind: .outline) { onEdit(session.id) }
                }
            }
        }
        .navigationTitle("Count #\(viewModel.session?.number ?? 0) report")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}

public struct StockCountHistoryView: View {
    @Bindable var viewModel: StockCountHistoryViewModel
    private let onSelect: (String, Bool) -> Void  // session id, whether it's finished

    public init(viewModel: StockCountHistoryViewModel, onSelect: @escaping (String, Bool) -> Void = { _, _ in }) {
        self.viewModel = viewModel
        self.onSelect = onSelect
    }

    public var body: some View {
        ScreenScroll {
            if viewModel.sessions.isEmpty {
                ManiEmptyState(icon: .checkCircle, title: "No counts yet", message: "Start a stock count from the Inventory menu.")
            } else {
                RowsCard {
                    ForEach(viewModel.sessions) { session in
                        ManiListRow(title: "Count #\(session.number) · \(session.scope.title)",
                                    subtitle: session.startedAt.formatted(date: .abbreviated, time: .shortened),
                                    value: "\(session.variance.count) mismatched",
                                    status: session.locked ? ("Done", .success) : ("Paused · tap to continue", .warning))
                            .contentShape(Rectangle())
                            .onTapGesture { onSelect(session.id, session.locked) }
                    }
                }
            }
        }
        .navigationTitle("Stock count history")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}
