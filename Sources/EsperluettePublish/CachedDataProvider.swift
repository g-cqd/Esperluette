internal import AemiJSON
public import EsperluetteCore
public import Foundation

/// Persistent disk-caching wrapper around any `Codable` ``DataProvider`` with configurable TTL
/// and optional stale-on-error resilience (ideal for remote API/CMS stores).
public struct CachedDataProvider<Upstream: DataProvider>: DataProvider where Upstream.Value: Codable {
    public typealias Value = Upstream.Value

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
        try await ProviderCacheStorage.load(
            namespace: "providers",
            key: upstream.cacheKey,
            ttlSeconds: ttlSeconds,
            allowStaleOnError: allowStaleOnError,
            cacheDirectory: context.cacheDirectory
        ) { _ in
            .fresh(try await upstream.load(in: context), etag: nil, lastModified: nil)
        }
    }
}

extension DataProvider where Value: Codable {
    /// Persists this provider's decoded value under `.esperluette/cache/v1/providers/` for `ttlSeconds`.
    public func cached(ttlSeconds: TimeInterval, allowStaleOnError: Bool = true) -> CachedDataProvider<Self> {
        CachedDataProvider(upstream: self, ttlSeconds: ttlSeconds, allowStaleOnError: allowStaleOnError)
    }
}
