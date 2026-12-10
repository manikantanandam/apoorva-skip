//
//  AdminSupport.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaModels

/// Who is performing an admin write; recorded on every audit event.
public struct AdminActor: Sendable, Equatable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    public init(user: AppUser) {
        self.init(id: user.id, name: user.name.isEmpty ? user.email : user.name)
    }
}

public enum AdminError: Error, LocalizedError, Equatable {
    case readOnly
    case reasonRequired
    case cannotModifySelf
    case notFound(String)
    case invalidValue(String)
    case nothingToChange
    /// The document changed since it was loaded (or since the edit being undone).
    case conflict(String)
    case notUndoable(String)

    public var errorDescription: String? {
        switch self {
        case .invalidValue(let message), .notUndoable(let message): message
        case .nothingToChange: "Nothing to change."
        case .conflict(let field): "\(field) changed since it was loaded. Reload and try again."
        case .readOnly: "The console is in read-only mode."
        case .reasonRequired: "Enter a reason for this change."
        case .cannotModifySelf: "You can't change your own account from the console."
        case .notFound(let path): "Nothing found at \(path)."
        }
    }
}

/// Blocks every admin write while the console is read-only. Services check it themselves, so a missing UI guard
/// can't slip a write through.
public final class AdminWriteGate: @unchecked Sendable {
    private let lock = NSLock()
    private var readOnly: Bool

    public init(isReadOnly: Bool = false) {
        readOnly = isReadOnly
    }

    public var isReadOnly: Bool {
        lock.withLock { readOnly }
    }

    public func setReadOnly(_ value: Bool) {
        lock.withLock { readOnly = value }
    }

    public func checkWritable() throws {
        if isReadOnly { throw AdminError.readOnly }
    }
}

func requireReason(_ reason: String) throws -> String {
    let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { throw AdminError.reasonRequired }
    return trimmed
}
