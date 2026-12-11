internal import AemiJSON
internal import Foundation

enum ProviderCacheStorage {
    struct Envelope<Value: Codable>: Codable {
        let cachedAtUnixSeconds: Double
        let etag: String?
        let lastModified: String?
        let value: Value
    }

    enum FetchOutcome<Value> {
        case notModified(etag: String?, lastModified: String?)
        case fresh(Value, etag: String?, lastModified: String?)
    }

    static func load<Value: Codable>(
        namespace: String,
        key: String,
        ttlSeconds: TimeInterval,
        allowStaleOnError: Bool,
        cacheDirectory: String?,
        fetch: (Envelope<Value>?) async throws -> FetchOutcome<Value>
    ) async throws -> Value {
        let diskCache = cacheDirectory.flatMap { $0.isEmpty ? nil : PersistentBuildCache(directory: $0) }
        let now = Date().timeIntervalSince1970
        let cached: Envelope<Value>? = diskCache.flatMap { cache in
            guard let raw = cache.get(namespace: namespace, key: key) else { return nil }
            return try? AemiJSON.JSONDecoder().decode(Envelope<Value>.self, from: raw)
        }

        if let envelope = cached, now - envelope.cachedAtUnixSeconds <= ttlSeconds {
            return envelope.value
        }

        do {
            let outcome = try await fetch(cached)
            let updated: Envelope<Value>
            switch outcome {
                case .notModified(let newETag, let newLastMod):
                    guard let existing = cached else {
                        preconditionFailure("notModified requires an existing cache entry")
                    }
                    updated = Envelope(
                        cachedAtUnixSeconds: now,
                        etag: newETag ?? existing.etag,
                        lastModified: newLastMod ?? existing.lastModified,
                        value: existing.value
                    )
                case .fresh(let freshValue, let etag, let lastMod):
                    updated = Envelope(
                        cachedAtUnixSeconds: now,
                        etag: etag,
                        lastModified: lastMod,
                        value: freshValue
                    )
            }
            if let diskCache, let encoded = try? AemiJSON.JSONEncoder().encodeToBytes(updated) {
                diskCache.set(namespace: namespace, key: key, value: encoded)
            }
            return updated.value
        } catch {
            if allowStaleOnError, let stale = cached {
                return stale.value
            }
            throw error
        }
    }
}
