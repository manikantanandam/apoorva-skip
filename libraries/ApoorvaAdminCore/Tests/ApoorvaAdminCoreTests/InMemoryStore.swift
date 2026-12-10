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

    func updateData(_ fields: [String: Any], path: String) async throws {
        lock.withLock {
            var merged = (documents[path] ?? [:]).merging(fields) { $1 }
            for (key, value) in fields where (value as? String) == StoreSentinel.deleteField {
                merged[key] = nil
            }
            documents[path] = merged
        }
    }
}
