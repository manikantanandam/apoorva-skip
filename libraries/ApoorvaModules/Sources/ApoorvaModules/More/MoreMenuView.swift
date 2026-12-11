//
//  MoreMenuView.swift
//  ApoorvaModules
//

import SwiftUI
import ManiSwiftUIComponents
import ApoorvaModels

/// Every destination reachable from the More tab. The coordinator maps these to routes.
public enum MoreMenuItem: Hashable, Sendable {
    case orders, heldBills, warranty
    case inventory, suppliers, reorder
    case cashflow, expenses, summary, insights, salesReports, salesAnalytics
    case staff, attendance, salary
    case settings, admin, console, help, developer
    case switchStaff
}

/// Counts shown next to menu chips ("Orders · 4"). Nil hides the count.
public struct MoreMenuCounts: Sendable, Equatable {
    public var openOrders: Int?
    public var heldBills: Int?
    public var reorder: Int?
    public var suppliersDue: Int?

    public init(openOrders: Int? = nil, heldBills: Int? = nil, reorder: Int? = nil, suppliersDue: Int? = nil) {
        self.openOrders = openOrders
        self.heldBills = heldBills
        self.reorder = reorder
        self.suppliersDue = suppliersDue
    }
}

/// Design 96: groups as chip rows (Sell · Stock · Money · People), then Settings / Admin / Help.
/// Items the member can't use are hidden (docs/10: UI hides, view models guard).
public struct MoreMenuView: View {
    @Environment(\.maniTheme) var theme
    private let session: AppSession
    private let counts: MoreMenuCounts
    private let showsDeveloper: Bool
    private let onSelect: (MoreMenuItem) -> Void
    private let onSearch: () -> Void
    private let invitations: InvitationsViewModel?
    @State var showsInvitations = false

    public init(session: AppSession, counts: MoreMenuCounts, showsDeveloper: Bool, invitations: InvitationsViewModel? = nil,
                onSelect: @escaping (MoreMenuItem) -> Void, onSearch: @escaping () -> Void) {
        self.session = session
        self.counts = counts
        self.showsDeveloper = showsDeveloper
        self.invitations = invitations
        self.onSelect = onSelect
        self.onSearch = onSearch
    }

    public var body: some View {
        ScreenScroll {
            ManiAppBar(title: "More") {
                EmptyView()
            } trailing: {
                Button(action: onSearch) {
                    ManiSwiftUIComponents.IconView(.search, size: 18, color: theme.base.text)
                }
            }
            ScreenSubtitle(text: hasOrganization ? "\(session.displayShopName) · \(session.role.title)" : "No organization")

            if hasOrganization {
                group("Sell", items: sellItems)
                group("Stock", items: stockItems)
                group("Money", items: moneyItems)
                group("People", items: peopleItems)
            }

            RowsCard {
                if let invitations {
                    NavRow(icon: .people,
                           title: invitations.count > 0 ? "Invitations (\(invitations.count))" : "Invitations",
                           subtitle: invitations.count > 0 ? "Shops that invited you to join" : "No pending invitations") {
                        showsInvitations = true
                    }
                    Divider()
                }
                NavRow(icon: .settings, title: "Settings", subtitle: "Billing style, printer, tax, language") { onSelect(.settings) }
                if hasOrganization {
                    Divider()
                    NavRow(icon: .people, title: "Switch staff", subtitle: session.actingMember.map { "Billing as \($0.name)" } ?? "Shared phone? Switch with a PIN") {
                        onSelect(.switchStaff)
                    }
                }
                if hasOrganization && session.can(.admin) {
                    Divider()
                    NavRow(icon: .shield, title: "Admin", subtitle: "Stores, staff & roles, theme") { onSelect(.admin) }
                }
                if session.isSuperAdmin {
                    Divider()
                    NavRow(icon: .globe, title: "Apoorva Console", subtitle: "Organisations, flags, support") { onSelect(.console) }
                }
                Divider()
                NavRow(icon: .help, title: "Help & feedback", subtitle: "Guides, WhatsApp support") { onSelect(.help) }
                if showsDeveloper {
                    Divider()
                    NavRow(icon: .key, title: "Developer", subtitle: "Environment, flags, logs") { onSelect(.developer) }
                }
            }
        }
        .task { await invitations?.refresh() }
        .sheet(isPresented: $showsInvitations) {
            if let invitations { InvitationsView(viewModel: invitations) }
        }
    }

    private var hasOrganization: Bool { session.orgId != nil }

    private typealias Item = (item: MoreMenuItem, title: String, count: Int?)

    private var sellItems: [Item] {
        var items: [Item] = []
        if session.ordersFlags.enabled { items.append((.orders, "Orders", counts.openOrders)) }
        if session.billingFlags.holdBills { items.append((.heldBills, "Held bills", counts.heldBills)) }
        if session.billingFlags.warranty { items.append((.warranty, "Warranty", nil)) }
        return items
    }

    private var stockItems: [Item] {
        var items: [Item] = [(.inventory, "Inventory", nil)]
        if session.suppliersFlags.enabled && session.can(.purchases) { items.append((.suppliers, "Suppliers", counts.suppliersDue)) }
        items.append((.reorder, "Reorder", counts.reorder))
        return items
    }

    private var moneyItems: [Item] {
        var items: [Item] = [(.cashflow, "Cashflow", nil)]
        if session.expensesFlags.enabled && session.can(.expenses) { items.append((.expenses, "Expenses", nil)) }
        items.append((.summary, "Summary", nil))
        if session.insightsFlags.view && session.can(.viewInsights) {
            items.append((.insights, "Insights", nil))
            items.append((.salesAnalytics, "Sales analytics", nil))
            items.append((.salesReports, "Sales reports", nil))
        }
        return items
    }

    private var peopleItems: [Item] {
        var items: [Item] = []
        if session.can(.viewInsights) { items.append((.staff, "Staff", nil)) }
        if session.staffFlags.attendance { items.append((.attendance, "Attendance", nil)) }
        if session.can(.paySalary) { items.append((.salary, "Salary", nil)) }
        return items
    }

    @ViewBuilder
    private func group(_ title: String, items: [Item]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                SectionHeader(title: title)
                FlowLayout {
                    ForEach(items, id: \.item) { entry in
                        ManiChip(entry.count.map { "\(entry.title) · \($0)" } ?? entry.title) {
                            onSelect(entry.item)
                        }
                    }
                }
            }
        }
    }
}
