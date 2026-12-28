//
//  SyncStorage.swift
//  ApoorvaOfflineStorage
//

import Foundation
import ApoorvaModels
import SkipSQLPlus
import ManiLogger

private let logger = AppLogger(category: .storage)

public final actor SyncStorage {
    private let db: SkipSqlDatabase

    /// Called on every cursor read (`isWrite == false`) and write (`true`), so the app can mirror
    /// cursors into remote diagnostics without this module depending on any observability service.
    public typealias CursorObserver = @Sendable (_ entity: String, _ timestamp: TimeInterval?, _ isWrite: Bool) -> Void

    private var cursorObserver: CursorObserver?

    public init(db: SkipSqlDatabase) {
        self.db = db
    }

    public func setCursorObserver(_ observer: CursorObserver?) {
        cursorObserver = observer
    }

    /// Fetches the last successful sync timestamp for a given entity collection (e.g., "InventoryItem").
    /// Returns 0 if the entity has never been synced.
    public func getLastSyncTimestamp(for entityName: String) async throws -> TimeInterval? {
        logger.debug("Getting last sync date for \(entityName)")
        let entity = try await db.withContext { context in
            try context.fetch(SyncState.self, primaryKeys: [.text(entityName)])
        }
        logger.info("sync cursor read entity=\(entityName) cursor=\(Self.describe(entity?.lastSyncTimestamp)) (delta pulls query from cursor - 10 min)")
        cursorObserver?(entityName, entity?.lastSyncTimestamp, false)
        return entity?.lastSyncTimestamp
    }

    /// Upserts the sync timestamp for a given entity.
    /// Safely creates the row if it doesn't exist, or updates it if it does.
    public func updateSyncTimestamp(for entityName: String, timestamp: TimeInterval) async throws {
        let query = """
        INSERT INTO \(SyncState.table.name) (entityName, lastSyncTimestamp)
        VALUES (?, ?)
        ON CONFLICT(entityName) DO UPDATE SET lastSyncTimestamp = excluded.lastSyncTimestamp;
        """

        try await db.withContext { context in
            try context.exec(sql: query,
                              parameters: [
                                  .text(entityName),
                                  .real(timestamp)
                              ]
            )
        }
        logger.info("sync cursor advanced entity=\(entityName) cursor=\(Self.describe(timestamp))")
        cursorObserver?(entityName, timestamp, true)
    }

    private static func describe(_ epoch: TimeInterval?) -> String {
        guard let epoch else { return "none" }
        return ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: epoch))
    }

    /// Clears the sync state for a specific entity, forcing a full fetch on the next sync.
    public func resetSyncState(for entityName: String) async throws {
        let query = "DELETE FROM \(SyncState.table.name) WHERE entityName = ?"
        try await db.withContext { context in
            try context.exec(sql: query, parameters: [
                .text(entityName)
            ])
        }
    }

    /// Clears all sync states (Useful for when a user logs out or switches organizations).
    public func resetAllSyncStates() async throws {
        let query = "DELETE FROM \(SyncState.table.name);"
        try await db.withContext { context in
            try context.exec(sql: query)
        }
    }
}
