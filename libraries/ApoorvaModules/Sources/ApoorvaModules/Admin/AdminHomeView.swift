//
//  AdminHomeView.swift
//  ApoorvaModules
//

import SwiftUI
import ManiSwiftUIComponents
import ApoorvaModels
import ApoorvaFeatureFlags

public enum AdminItem: Hashable, Sendable {
    case organization, stores, members, permissions, theme, features, audit
}

/// Design 109: org overview KPIs and the admin sections. Owner only.
public struct AdminHomeView: View {
    private let session: AppSession
    private let memberCount: Int
    private let lastSync: Date?
    private let onSelect: (AdminItem) -> Void

    public init(session: AppSession, memberCount: Int, lastSync: Date?, onSelect: @escaping (AdminItem) -> Void) {
        self.session = session
        self.memberCount = memberCount
        self.lastSync = lastSync
        self.onSelect = onSelect
    }

    /// Count of "on" fields across the user-facing groups (auth/kill are security/ops-sensitive and
    /// excluded, same as before).
    private var featuresOn: Int {
        [trueFieldCount(session.billingFlags), trueFieldCount(session.printingFlags),
         trueFieldCount(session.inventoryFlags), trueFieldCount(session.insightsFlags),
         trueFieldCount(session.staffFlags), trueFieldCount(session.offersFlags),
         trueFieldCount(session.summaryFlags), trueFieldCount(session.planFlags),
         trueFieldCount(session.ordersFlags), trueFieldCount(session.suppliersFlags),
         trueFieldCount(session.expensesFlags)].reduce(0, +)
    }

    /// How many `Bool` properties on a config value are currently `true` — via `Mirror`, so this
    /// works for any config struct without a shared protocol or a hand-maintained field list.
    private func trueFieldCount(_ config: Any) -> Int {
        Mirror(reflecting: config).children.compactMap { $0.value as? Bool }.filter { $0 }.count
    }

    public var body: some View {
        ScreenScroll {
            ScreenSubtitle(text: session.displayShopName)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: ManiSpacing.sm) {
                ManiKPITile(title: "Stores", value: "\(max(session.stores.count, 1))", isHighlighted: true)
                ManiKPITile(title: "Staff", value: "\(memberCount)")
                ManiKPITile(title: "Features on", value: "\(featuresOn)")
                ManiKPITile(title: "Last sync", value: lastSync?.timeOnly ?? "—")
            }
            RowsCard {
                NavRow(icon: .globe, title: "Organization details", subtitle: "Profile, plan, tax, payments, team") { onSelect(.organization) }
                Divider()
                NavRow(icon: .store, title: "Stores", subtitle: "Shop details, type, printer") { onSelect(.stores) }
                Divider()
                NavRow(icon: .people, title: "Staff & roles", subtitle: "Roles, store access") { onSelect(.members) }
                Divider()
                NavRow(icon: .shield, title: "Permissions", subtitle: "What each role can do") { onSelect(.permissions) }
                Divider()
                NavRow(icon: .palette, title: "Theme", subtitle: "Colour, Clean / Bold, font, lock") { onSelect(.theme) }
                Divider()
                NavRow(icon: .flag, title: "Features", subtitle: "Turn features on or off") { onSelect(.features) }
                Divider()
                NavRow(icon: .history, title: "Audit log", subtitle: "Who did what, when") { onSelect(.audit) }
            }
        }
        .navigationTitle("Admin")
    }
}
