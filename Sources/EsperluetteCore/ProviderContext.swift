internal import Foundation

/// Execution context passed to ``DataProvider/load(in:)`` providing filesystem path resolution,
/// persistent cache directory location, draft visibility, and an injectable HTTP transport.
public struct ProviderContext: Sendable {
    public typealias HTTPFetcher = @Sendable (String, [String: String]) async throws -> HTTPProviderResponse

    public let rootDirectory: String
    public let cacheDirectory: String?
    public let includeDrafts: Bool
    public let fetchHTTP: HTTPFetcher

    public init(
        rootDirectory: String,
        cacheDirectory: String? = nil,
        includeDrafts: Bool = false,
        fetchHTTP: @escaping HTTPFetcher = { url, _ in
            throw ProviderError.transportUnavailable(url: url)
        }
    ) {
        self.rootDirectory = rootDirectory
        self.cacheDirectory = cacheDirectory
        self.includeDrafts = includeDrafts
        self.fetchHTTP = fetchHTTP
    }

    /// Resolves a repository-relative path against ``rootDirectory``.
    public func resolvePath(_ relative: String) -> String {
        SiteDirectory("").resolve(inRoot: rootDirectory, child: relative)
    }

    /// Resolves a predefined ``SiteDirectory`` (and optional child path) against ``rootDirectory``.
    public func resolvePath(_ directory: SiteDirectory, _ child: String? = nil) -> String {
        directory.resolve(inRoot: rootDirectory, child: child)
    }
}
