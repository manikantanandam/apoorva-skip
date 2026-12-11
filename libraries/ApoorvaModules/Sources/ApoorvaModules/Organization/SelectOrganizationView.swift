//
//  SelectOrganizationView.swift
//  ApoorvaModules
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

/// Full-screen picker for a user who has assigned organizations but none selected. Picking one saves it as
/// `selectedOrganization`; the session listener then moves the app on to the tabs.
public struct SelectOrganizationView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: OrganizationListViewModel

    public init(viewModel: OrganizationListViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Choose organization")

            ScreenSubtitle(text: "Select the organization you want to work in. You can switch later from More.")
                .padding(.horizontal, ManiSpacing.lg)
                .padding(.top, ManiSpacing.sm)

            if let errorMessage = viewModel.errorMessage {
                ManiNote(errorMessage, kind: .error)
                    .padding(.horizontal, ManiSpacing.lg)
                    .padding(.top, ManiSpacing.sm)
            }

            if viewModel.isLoading && viewModel.organizations.isEmpty {
                Spacer()
                ProgressView()
                Spacer()
            } else {
                List {
                    ForEach(viewModel.organizations) { org in
                        ManiListRow(
                            avatar: ManiAvatar(initials: String(org.name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()),
                            title: org.name,
                            action: {
                                Task { _ = await viewModel.select(org) }
                            }
                        )
                        .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task { await viewModel.load() }
    }
}
