//
//  RemoteConfigCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A plain, non-generic listing of every Remote Config parameter — for Developer Settings and
/// compiled-defaults purposes only. Intentionally not derived from `FeatureFlag<Value>` generically
/// (that would need type erasure across groups/scalars); each entry's `key`/`title`/`kind` is just
/// duplicated by hand to keep this list and the real work it does (parse JSON text, prune stale
/// override keys) simple and concrete. Add a line here alongside any new `FeatureFlag` case.
public enum RemoteConfigCatalog {
    public struct Entry: Sendable {
        public let key: String
        public let title: String
        public let kind: RemoteConfigValueKind
    }

    public static let entries: [Entry] = [
        Entry(key: "auth", title: "Auth", kind: .object),
        Entry(key: "billing", title: "Billing", kind: .object),
        Entry(key: "printing", title: "Printing", kind: .object),
        Entry(key: "inventory", title: "Inventory", kind: .object),
        Entry(key: "insights", title: "Insights", kind: .object),
        Entry(key: "staff", title: "Staff", kind: .object),
        Entry(key: "offers", title: "Offers", kind: .object),
        Entry(key: "summary", title: "Summary", kind: .object),
        Entry(key: "plan", title: "Plan", kind: .object),
        Entry(key: "kill", title: "Kill", kind: .object),
        Entry(key: "orders", title: "Orders", kind: .object),
        Entry(key: "suppliers", title: "Suppliers", kind: .object),
        Entry(key: "expenses", title: "Expenses", kind: .object),
        Entry(key: "min_app_version", title: "Min App Version", kind: .string),
        Entry(key: "sync.interval_sec", title: "Sync Interval Sec", kind: .number)
    ]
}
