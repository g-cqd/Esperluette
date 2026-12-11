public import EsperluetteCore
public import Foundation

/// Persistent disk-caching wrapper for ``HTTPProvider`` supporting TTL hits, conditional
/// `If-None-Match` (`ETag`) / `If-Modified-Since` (`Last-Modified`) revalidation (`304 Not Modified`),
/// and optional stale-on-error resilience.
public struct CachedHTTPProvider<Value: Codable & Sendable>: DataProvider {
    public let upstream: HTTPProvider<Value>
    public let ttlSeconds: TimeInterval
    public let useConditionalHeaders: Bool
    public let allowStaleOnError: Bool

    public init(
        upstream: HTTPProvider<Value>,
        ttlSeconds: TimeInterval,
        useConditionalHeaders: Bool = true,
        allowStaleOnError: Bool = true
    ) {
        self.upstream = upstream
        self.ttlSeconds = max(0, ttlSeconds)
        self.useConditionalHeaders = useConditionalHeaders
        self.allowStaleOnError = allowStaleOnError
    }

    public var cacheKey: String { "cached-http(\(upstream.cacheKey),ttl=\(Int(ttlSeconds)))" }

    public func load(in context: ProviderContext) async throws -> Value {
        try await ProviderCacheStorage.load(
            namespace: "http-providers",
            key: upstream.cacheKey,
            ttlSeconds: ttlSeconds,
            allowStaleOnError: allowStaleOnError,
            cacheDirectory: context.cacheDirectory
        ) { cached in
            var requestHeaders = upstream.headers
            if useConditionalHeaders, let envelope = cached {
                if let etag = envelope.etag { requestHeaders["If-None-Match"] = etag }
                if let lastMod = envelope.lastModified { requestHeaders["If-Modified-Since"] = lastMod }
            }
            let response = try await context.fetchHTTP(upstream.url, requestHeaders)
            if response.statusCode == 304, cached != nil {
                return .notModified(
                    etag: response.headers["etag"],
                    lastModified: response.headers["last-modified"]
                )
            }
            guard response.isSuccess else {
                throw ProviderError.httpStatus(url: upstream.url, statusCode: response.statusCode)
            }
            let decoded = try upstream.decodeResponse(response)
            return .fresh(
                decoded,
                etag: response.headers["etag"],
                lastModified: response.headers["last-modified"]
            )
        }
    }
}

extension HTTPProvider where Value: Codable {
    /// Caches this HTTP provider with TTL and conditional `ETag` / `If-None-Match` (`304`) revalidation.
    public func cachedWithETag(
        ttlSeconds: TimeInterval,
        allowStaleOnError: Bool = true
    ) -> CachedHTTPProvider<Value> {
        CachedHTTPProvider(
            upstream: self,
            ttlSeconds: ttlSeconds,
            useConditionalHeaders: true,
            allowStaleOnError: allowStaleOnError
        )
    }
}
