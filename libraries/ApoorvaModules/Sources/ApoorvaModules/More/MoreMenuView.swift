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
    case bills, salesAnalytics, salesReports, progressReports, inventoryReports
    case cashflow, cashflowAnalytics, expenses, summary
    case staff, attendance, salary
    case customers, customerOffers
    case account, appearance, admin, console, help, developer
}

/// Which tab a `MoreMenuView` is the root of: the business groups or the account / settings rows.
public enum MoreMenuMode: Sendable {
    case store, settings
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

/// Design 96: groups as chip rows (Sell · Sales · Stock · Money · People) on the Store tab; Settings / Admin / Help
/// rows on the Settings tab. Items the member can't use are hidden (docs/10: UI hides, view models guard).
public struct MoreMenuView: View {
    @Environment(\.maniTheme) var theme
    private let mode: MoreMenuMode
    private let session: AppSession
    private let counts: MoreMenuCounts
    private let showsDeveloper: Bool
    private let onSelect: (MoreMenuItem) -> Void
    private let invitations: InvitationsViewModel?
    @State var showsInvitations = false

    public init(mode: MoreMenuMode = .store, session: AppSession, counts: MoreMenuCounts, showsDeveloper: Bool,
                invitations: InvitationsViewModel? = nil, onSelect: @escaping (MoreMenuItem) -> Void) {
        self.mode = mode
        self.session = session
        self.counts = counts
        self.showsDeveloper = showsDeveloper
        self.invitations = invitations
        self.onSelect = onSelect
    }

    public var body: some View {
        ScreenScroll {
            ManiAppBar(title: mode == .store ? "Store" : "Settings") {
                EmptyView()
            } trailing: {
                EmptyView()
            }
            ScreenSubtitle(text: hasOrganization ? "\(session.displayShopName) · \(session.role.title)" : "No organization")

            if mode == .store && hasOrganization {
                group("Sell", items: sellItems)
                group("Customers", items: customerItems)
                group("Offers", items: offerItems)
                group("Sales", items: salesItems)
                group("Stock", items: stockItems)
                group("Money", items: moneyItems)
                group("People", items: peopleItems)
                group("Reports", items: reportItems)
            }

            if mode == .settings {
                settingsRows
            }
        }
        .task { if mode == .settings { await invitations?.refresh() } }
        .sheet(isPresented: $showsInvitations) {
            if let invitations { InvitationsView(viewModel: invitations) }
        }
    }

    private var settingsRows: some View {
        RowsCard {
            if session.invitationsFlags.enabled, let invitations {
                NavRow(icon: .people,
                       title: invitations.count > 0 ? "Invitations (\(invitations.count))" : "Invitations",
                       subtitle: invitations.count > 0 ? "Shops that invited you to join" : "No pending invitations") {
                    showsInvitations = true
                }
                Divider()
            }
            NavRow(icon: .customer, title: "Account", subtitle: "Profile, security, sign out") { onSelect(.account) }
            if session.designFlags.enabled {
                Divider()
                NavRow(icon: .palette, title: "Appearance", subtitle: "Light / dark, accent colour") { onSelect(.appearance) }
            }
            if hasOrganization && session.adminFlags.enabled && session.can(.admin) {
                Divider()
                NavRow(icon: .shield, title: "Admin", subtitle: "Stores, staff & roles, theme") { onSelect(.admin) }
            }
            if session.isSuperAdmin {
                Divider()
                NavRow(icon: .globe, title: "Apoorva Console", subtitle: "Organisations, flags, support") { onSelect(.console) }
            }
            if session.helpFlags.enabled {
                Divider()
                NavRow(icon: .help, title: "Help & feedback", subtitle: "Guides, WhatsApp support") { onSelect(.help) }
            }
            if showsDeveloper {
                Divider()
                NavRow(icon: .key, title: "Developer", subtitle: "Environment, flags, logs") { onSelect(.developer) }
            }
        }
    }

    private var hasOrganization: Bool { session.orgId != nil }

    private typealias Item = (item: MoreMenuItem, title: String, count: Int?)

    private var sellItems: [Item] {
        var items: [Item] = []
        if session.ordersFlags.enabled { items.append((.orders, "Orders", counts.openOrders)) }
        // Resuming a held bill opens New Bill, so it needs `create` too.
        if session.billingFlags.holdBills && session.billingFlags.create { items.append((.heldBills, "Held bills", counts.heldBills)) }
        if session.billingFlags.warranty { items.append((.warranty, "Warranty", nil)) }
        return items
    }

    private var customerItems: [Item] {
        guard session.customerFlags.enabled else { return [] }
        return [(.customers, "Customers", nil)]
    }

    private var offerItems: [Item] {
        guard session.offersFlags.enabled, session.offersFlags.messages else { return [] }
        return [(.customerOffers, "Offers", nil)]
    }

    private var stockItems: [Item] {
        var items: [Item] = [(.inventory, "Inventory", nil)]
        if session.suppliersFlags.enabled && session.can(.purchases) { items.append((.suppliers, "Suppliers", counts.suppliersDue)) }
        if session.inventoryFlags.reorder { items.append((.reorder, "Reorder", counts.reorder)) }
        return items
    }

    private var moneyItems: [Item] {
        var items: [Item] = []
        if session.cashflowFlags.enabled {
            items.append((.cashflow, "Cashflow", nil))
            items.append((.cashflowAnalytics, "Cashflow analytics", nil))
        }
        if session.expensesFlags.enabled && session.can(.expenses) { items.append((.expenses, "Expenses", nil)) }
        items.append((.summary, "Summary", nil))
        return items
    }

    private var salesItems: [Item] {
        var items: [Item] = [(.bills, "Bills", nil)]
        if session.insightsFlags.enabled && session.insightsFlags.view && session.can(.viewInsights) {
            items.append((.salesAnalytics, "Sales analytics", nil))
            items.append((.salesReports, "Sales reports", nil))
        }
        return items
    }

    /// Cross-cutting reports that combine sales and cashflow.
    private var reportItems: [Item] {
        guard session.insightsFlags.enabled && session.insightsFlags.view && session.can(.viewInsights) else { return [] }
        return [(.progressReports, "Monthly & yearly", nil), (.inventoryReports, "Inventory reports", nil)]
    }

    private var peopleItems: [Item] {
        var items: [Item] = []
        if session.staffFlags.enabled && session.insightsFlags.enabled && session.can(.viewInsights) { items.append((.staff, "Staff", nil)) }
        if session.staffFlags.attendance { items.append((.attendance, "Attendance", nil)) }
        if session.staffFlags.salary && session.can(.paySalary) { items.append((.salary, "Salary", nil)) }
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
