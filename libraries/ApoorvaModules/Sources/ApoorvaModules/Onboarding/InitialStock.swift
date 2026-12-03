//
//  InitialStock.swift
//  ApoorvaModules
//
//  Starting stock for shops moving from paper/another app: bulk CSV import or add items one by
//  one, reusing the regular Inventory screens so there's no separate write path to keep in sync.
//

import SwiftUI
import Observation
import ManiSwiftUIComponents

@MainActor
@Observable
public final class InitialStockViewModel {
    public enum Mode: String, CaseIterable, Sendable { case bulk = "Import from CSV", manual = "Add one by one" }

    public var mode: Mode = .bulk
    public let importViewModel: ItemImportViewModel

    public init(importViewModel: ItemImportViewModel) {
        self.importViewModel = importViewModel
    }
}

public struct InitialStockView: View {
    @Bindable var viewModel: InitialStockViewModel
    private let onAddManually: () -> Void
    private let onImported: (Int) -> Void
    private let onSkip: () -> Void

    public init(viewModel: InitialStockViewModel, onAddManually: @escaping () -> Void, onImported: @escaping (Int) -> Void,
                onSkip: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onAddManually = onAddManually
        self.onImported = onImported
        self.onSkip = onSkip
    }

    public var body: some View {
        VStack(spacing: ManiSpacing.sm) {
            ManiSegmentedControl(selection: $viewModel.mode, options: InitialStockViewModel.Mode.allCases.map { ($0, $0.rawValue) })
                .padding(.horizontal)
            switch viewModel.mode {
            case .bulk:
                ItemImportView(viewModel: viewModel.importViewModel, onDone: onImported)
            case .manual:
                ScreenScroll {
                    ManiEmptyState(icon: .box, title: "Add your first items",
                                   message: "You'll add name, price and starting stock for each item.",
                                   actionTitle: "Add an item", action: onAddManually)
                } bottom: {
                    ManiButton("Skip for now", kind: .outline, action: onSkip)
                }
            }
        }
        .navigationTitle("Starting stock")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Skip", action: onSkip) }
        }
    }
}
