//
//  AdminMigration.swift
//  ApoorvaAdminCore
//

import Foundation

/// Where a migration looks.
public enum AdminMigrationScope: Sendable, Equatable {
    case topLevel(String)
    /// The collection under every organization.
    case allOrgs(String)
    case org(id: String, collection: String)

    public var collection: String {
        switch self {
        case .topLevel(let name), .allOrgs(let name), .org(_, let name): name
        }
    }

    public var description: String {
        switch self {
        case .topLevel(let name): name
        case .allOrgs(let name): "organizations/*/\(name)"
        case .org(let id, let name): "organizations/\(id)/\(name)"
        }
    }
}

/// A repair expressed as a pure function of one document: the edits it needs, or none when the document is already
/// right. Because a fixed document yields no edits, running a migration twice is harmless (idempotent) and a partly
/// finished run is resumed by scanning again.
public protocol AdminMigration: Sendable {
    var id: String { get }
    var title: String { get }
    func edits(for document: AdminDocument) -> [AdminFieldEdit]
}

/// Adds `field` with a default wherever it is absent. Additive only, so it never overwrites data.
public struct BackfillFieldMigration: AdminMigration {
    public let field: String
    public let value: AdminFieldValue

    public init(field: String, value: AdminFieldValue) {
        self.field = field
        self.value = value
    }

    public var id: String { "backfill.\(field)" }
    public var title: String { "Add “\(field)” where missing" }

    public func edits(for document: AdminDocument) -> [AdminFieldEdit] {
        document.fields[field] == nil ? [AdminFieldEdit(field: field, value: value)] : []
    }
}

/// Turns legacy date *text* (`31 March 2026 at 19:53:12 UTC+05:30`, or ISO 8601) into a real Timestamp.
/// Numbers are left alone on purpose: some fields (e.g. `dailyCashflowSummaries.updatedAt`) are numbers by design.
public struct LegacyDateMigration: AdminMigration {
    public let field: String

    public init(field: String) {
        self.field = field
    }

    public var id: String { "legacyDate.\(field)" }
    public var title: String { "Convert “\(field)” text dates to Timestamp" }

    public func edits(for document: AdminDocument) -> [AdminFieldEdit] {
        guard case .string(let text)? = document.fields[field], let date = Self.parse(text) else { return [] }
        return [AdminFieldEdit(field: field, value: .timestamp(date))]
    }

    static func parse(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let consoleStyle = DateFormatter()
        consoleStyle.locale = Locale(identifier: "en_US_POSIX")
        consoleStyle.dateFormat = "d MMMM yyyy 'at' HH:mm:ss 'UTC'xxx"
        if let date = consoleStyle.date(from: trimmed) { return date }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: trimmed) ?? ISO8601DateFormatter().date(from: trimmed)
    }
}

/// One document a migration would change.
public struct AdminMigrationItem: Sendable, Equatable, Identifiable {
    public let path: String
    public let changes: [AdminFieldChange]
    public var id: String { path }
}

/// The result of a dry run: nothing has been written.
public struct AdminMigrationReport: Sendable, Equatable {
    public let migrationId: String
    public let title: String
    public let scope: AdminMigrationScope
    public let scanned: Int
    public let items: [AdminMigrationItem]
    /// The scan stopped at the document cap, so more may need fixing.
    public let isCapped: Bool

    public var affected: Int { items.count }
}

public struct AdminMigrationProgress: Sendable, Equatable {
    public let done: Int
    public let total: Int
}

/// What a finished (or rolled back) run did.
public struct AdminMigrationRun: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let applied: Int
    /// Documents that changed since the scan, so were left untouched.
    public let skipped: Int
    public let failed: Int
    public let wasCancelled: Bool
}
