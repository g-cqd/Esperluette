/// Composable ``DataProvider`` that attempts `primary` and falls back to `secondary` on failure.
public struct FallbackDataProvider<Primary: DataProvider, Secondary: DataProvider>: DataProvider
where Primary.Value == Secondary.Value {
    public typealias Value = Primary.Value

    public let primary: Primary
    public let secondary: Secondary

    public init(primary: Primary, secondary: Secondary) {
        self.primary = primary
        self.secondary = secondary
    }

    public var cacheKey: String { "fallback(\(primary.cacheKey),\(secondary.cacheKey))" }

    public var watchedPaths: [String] {
        var seen: Set<String> = []
        var merged: [String] = []
        for path in primary.watchedPaths + secondary.watchedPaths where seen.insert(path).inserted {
            merged.append(path)
        }
        return merged
    }

    public func load(in context: ProviderContext) async throws -> Value {
        do {
            return try await primary.load(in: context)
        } catch {
            return try await secondary.load(in: context)
        }
    }
}
