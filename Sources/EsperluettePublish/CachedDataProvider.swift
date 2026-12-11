internal import AemiJSON
public import EsperluetteCore
public import Foundation

/// Persistent disk-caching wrapper around any `Codable` ``DataProvider`` with configurable TTL
/// and optional stale-on-error resilience (ideal for remote API/CMS stores).
public struct CachedDataProvider<Upstream: DataProvider>: DataProvider where Upstream.Value: Codable {
    public typealias Value = Upstream.Value

    private struct CacheEnvelope: Codable {
        let cachedAtUnixSeconds: Double
        let value: Value
    }

    public let upstream: Upstream
    public let ttlSeconds: TimeInterval
    public let allowStaleOnError: Bool

    public init(upstream: Upstream, ttlSeconds: TimeInterval, allowStaleOnError: Bool = true) {
        self.upstream = upstream
        self.ttlSeconds = max(0, ttlSeconds)
        self.allowStaleOnError = allowStaleOnError
    }

    public var cacheKey: String { "cached(\(upstream.cacheKey),ttl=\(Int(ttlSeconds)))" }
    public var watchedPaths: [String] { upstream.watchedPaths }

    public func load(in context: ProviderContext) async throws -> Value {
        let diskCache = context.cacheDirectory.flatMap { $0.isEmpty ? nil : PersistentBuildCache(directory: $0) }
        let now = Date().timeIntervalSince1970
        let cachedEnvelope: CacheEnvelope? = diskCache.flatMap { cache in
            guard let raw = cache.get(namespace: "providers", key: upstream.cacheKey) else { return nil }
            return try? AemiJSON.JSONDecoder().decode(CacheEnvelope.self, from: raw)
        }

        if let envelope = cachedEnvelope, now - envelope.cachedAtUnixSeconds <= ttlSeconds {
            return envelope.value
        }

        do {
            let fresh = try await upstream.load(in: context)
            if let diskCache,
                let encoded = try? AemiJSON.JSONEncoder()
                    .encodeToBytes(
                        CacheEnvelope(cachedAtUnixSeconds: now, value: fresh)
                    )
            {
                diskCache.set(namespace: "providers", key: upstream.cacheKey, value: encoded)
            }
            return fresh
        } catch {
            if allowStaleOnError, let stale = cachedEnvelope {
                return stale.value
            }
            throw error
        }
    }
}

extension DataProvider where Value: Codable {
    /// Persists this provider's decoded value under `.esperluette/cache/v1/providers/` for `ttlSeconds`.
    public func cached(ttlSeconds: TimeInterval, allowStaleOnError: Bool = true) -> CachedDataProvider<Self> {
        CachedDataProvider(upstream: self, ttlSeconds: ttlSeconds, allowStaleOnError: allowStaleOnError)
    }
}
