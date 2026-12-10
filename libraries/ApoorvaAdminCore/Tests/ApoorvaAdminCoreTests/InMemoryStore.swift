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
            documents.compactMap { key, data in
                guard key.hasPrefix(path + "/"), !key.dropFirst(path.count + 1).contains("/") else { return nil }
                for case .arrayContains(let field, let value) in query.conditions {
                    guard (data[field] as? [String])?.contains(value) == true else { return nil }
                }
                return StoreDocument(id: String(key.dropFirst(path.count + 1)), data: data)
            }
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
            documents[path] = (documents[path] ?? [:]).merging(fields) { $1 }
        }
    }
}
