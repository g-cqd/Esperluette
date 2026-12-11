/// Composable ``DataProvider`` that transforms an upstream provider's loaded value.
public struct MappedDataProvider<Upstream: DataProvider, Value: Sendable>: DataProvider {
    public let upstream: Upstream
    public let cacheTag: String
    private let transform: @Sendable (Upstream.Value) throws -> Value

    public init(
        upstream: Upstream,
        cacheTag: String = "map",
        transform: @escaping @Sendable (Upstream.Value) throws -> Value
    ) {
        self.upstream = upstream
        self.cacheTag = cacheTag
        self.transform = transform
    }

    public var cacheKey: String { "\(upstream.cacheKey)|\(cacheTag)" }
    public var watchedPaths: [String] { upstream.watchedPaths }

    public func load(in context: ProviderContext) async throws -> Value {
        let raw = try await upstream.load(in: context)
        return try transform(raw)
    }
}
