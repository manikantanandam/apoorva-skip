import Foundation
import ApoorvaServices

/// Minimal `FirestoreStoring` for admin service tests: documents keyed by full path, `arrayContains` queries only.
final class InMemoryStore: FirestoreStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var documents: [String: [String: Any]] = [:]

    func seed(_ path: String, _ data: [String: Any]) {
        lock.withLock { documents[path] = data }
    }

    func data(at path: String) -> [String: Any]? {
        lock.withLock { documents[path] }
    }

    func paths(in collection: String) -> [String] {
        lock.withLock { documents.keys.filter { $0.hasPrefix(collection + "/") }.sorted() }
    }

    func getDocuments(collection path: String, query: StoreQuery) async throws -> [StoreDocument] {
        lock.withLock {
            let matches = documents.keys.sorted().compactMap { key -> StoreDocument? in
                guard key.hasPrefix(path + "/"), !key.dropFirst(path.count + 1).contains("/"),
                      let data = documents[key] else { return nil }
                for condition in query.conditions {
                    switch condition {
                    case .arrayContains(let field, let value):
                        guard (data[field] as? [String])?.contains(value) == true else { return nil }
                    case .dateRange(let field, let from, let to):
                        guard let date = data[field] as? Date,
                              from.map({ date >= $0 }) ?? true, to.map({ date < $0 }) ?? true else { return nil }
                    case .equalsString(let field, let value):
                        guard data[field] as? String == value else { return nil }
                    default:
                        break
                    }
                }
                return StoreDocument(id: String(key.dropFirst(path.count + 1)), data: data)
            }
            let afterCursor = query.startAfterDocumentId.map { cursor in matches.filter { $0.id > cursor } } ?? matches
            return query.limit.map { Array(afterCursor.prefix($0)) } ?? afterCursor
        }
    }

    func getDocument(path: String) async throws -> StoreDocument? {
        lock.withLock {
            documents[path].map { StoreDocument(id: String(path.split(separator: "/").last ?? ""), data: $0) }
        }
    }

    func setData(_ data: [String: Any], path: String, merge: Bool) throws {
        lock.withLock {
            documents[path] = merge ? (documents[path] ?? [:]).merging(data) { $1 } : data
        }
    }

    /// Writes `value` at a dotted field path, understanding the delete and array sentinels.
    private static func apply(_ value: Any, at path: ArraySlice<String>, to map: inout [String: Any]) {
        guard let key = path.first else { return }
        if path.count > 1 {
            var child = map[key] as? [String: Any] ?? [:]
            apply(value, at: path.dropFirst(), to: &child)
            map[key] = child
        } else if (value as? String) == StoreSentinel.deleteField {
            map[key] = nil
        } else if let union = value as? StoreArrayUnion {
            let existing = map[key] as? [String] ?? []
            map[key] = existing + (union.elements as? [String] ?? []).filter { !existing.contains($0) }
        } else if let removal = value as? StoreArrayRemove {
            let removed = removal.elements as? [String] ?? []
            map[key] = (map[key] as? [String] ?? []).filter { !removed.contains($0) }
        } else {
            map[key] = value
        }
    }

    func updateData(_ fields: [String: Any], path: String) async throws {
        lock.withLock {
            var merged = documents[path] ?? [:]
            for (key, value) in fields {
                let parts = key.split(separator: ".").map(String.init)
                Self.apply(value, at: parts[...], to: &merged)
            }
            documents[path] = merged
        }
    }
}
