//
//  AdminBackupStore.swift
//  ApoorvaAdminCore
//

import Foundation

/// A typed value as text, so a backup restores exactly what was there (same scheme as audit undo).
struct AdminValueSnapshot: Codable, Sendable, Equatable {
    let type: String
    let text: String

    init(_ value: AdminFieldValue) {
        type = value.typeName
        text = value.editableText
    }

    func value() throws -> AdminFieldValue {
        guard let fieldType = AdminFieldType(rawValue: type) else {
            throw AdminError.notUndoable("A backed-up value of type \(type) can't be restored.")
        }
        return try AdminFieldValue.parse(text, as: fieldType)
    }
}

struct AdminBackupChange: Codable, Sendable, Equatable {
    let field: String
    /// nil = the field was absent.
    let before: AdminValueSnapshot?
    /// nil = the migration removed the field.
    let after: AdminValueSnapshot?
}

struct AdminBackupItem: Codable, Sendable, Equatable {
    let path: String
    let changes: [AdminBackupChange]
}

/// Everything a migration run replaced, written *before* the first write so a run can always be rolled back.
struct AdminMigrationBackup: Codable, Sendable, Equatable {
    let runId: String
    let migrationId: String
    let title: String
    let scope: String
    let createdAt: Date
    let actorName: String
    let reason: String
    let items: [AdminBackupItem]
}

public struct AdminBackupSummary: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let scope: String
    public let createdAt: Date
    public let actorName: String
    public let documentCount: Int
    public let isRolledBack: Bool
}

/// JSON files in a folder (one per run, plus an empty `<id>.rolledback` marker once rolled back).
public struct AdminBackupStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `~/Library/Application Support/ApoorvaAdmin/backups/<environment>`.
    public static func defaultDirectory(environment: AdminEnvironment) -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appending(path: "ApoorvaAdmin/backups/\(environment.rawValue)", directoryHint: .isDirectory)
    }

    func save(_ backup: AdminMigrationBackup) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.encoder.encode(backup).write(to: file(backup.runId), options: .atomic)
    }

    func load(runId: String) throws -> AdminMigrationBackup {
        guard let data = try? Data(contentsOf: file(runId)) else {
            throw AdminError.notFound("backup \(runId)")
        }
        return try Self.decoder.decode(AdminMigrationBackup.self, from: data)
    }

    func markRolledBack(runId: String) throws {
        try Data().write(to: directory.appending(path: "\(runId).rolledback"))
    }

    /// Newest first.
    public func list() -> [AdminBackupSummary] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { url -> AdminBackupSummary? in
                guard let data = try? Data(contentsOf: url),
                      let backup = try? Self.decoder.decode(AdminMigrationBackup.self, from: data) else { return nil }
                let marker = directory.appending(path: "\(backup.runId).rolledback")
                return AdminBackupSummary(id: backup.runId, title: backup.title, scope: backup.scope,
                                          createdAt: backup.createdAt, actorName: backup.actorName,
                                          documentCount: backup.items.count,
                                          isRolledBack: FileManager.default.fileExists(atPath: marker.path))
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func file(_ runId: String) -> URL {
        directory.appending(path: "\(runId).json")
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
