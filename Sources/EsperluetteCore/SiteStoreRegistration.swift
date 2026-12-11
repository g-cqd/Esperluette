/// Type-erased ``SiteStore`` registration consumed by ``SiteStoreBuilder`` and loaded concurrently
/// by Esperluette before route generation and page rendering.
public struct SiteStoreRegistration: Sendable {
    public let storeTypeID: ObjectIdentifier
    public let cacheKey: String
    public let watchedPaths: [String]
    private let loader: @Sendable (ProviderContext) async throws -> any Sendable

    public init<S: SiteStore>(_ _: S.Type) {
        let provider = S.provider
        self.storeTypeID = ObjectIdentifier(S.self)
        self.cacheKey = provider.cacheKey
        self.watchedPaths = provider.watchedPaths
        self.loader = { context in
            try await provider.load(in: context)
        }
    }

    /// Executes the underlying ``DataProvider`` and returns the loaded value.
    public func load(in context: ProviderContext) async throws -> any Sendable {
        try await loader(context)
    }
}
