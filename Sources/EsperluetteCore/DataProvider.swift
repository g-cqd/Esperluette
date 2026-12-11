/// Protocol for any typed, `Sendable`, build-time loadable data or content source.
///
/// Conforming types can read from the local filesystem, SwiftPM `Bundle` resources, remote HTTP
/// endpoints, databases, or compose existing providers via `.map`, `.filter`, `.sorted`,
/// `.fallback(to:)`, and `.cached(ttl:)`.
public protocol DataProvider<Value>: Sendable {
    associatedtype Value: Sendable

    /// Stable identity used for build-session memoization and persistent disk caching.
    var cacheKey: String { get }

    /// Repository-relative paths watched by `esperluette dev` (empty for pure remote providers).
    var watchedPaths: [String] { get }

    /// Loads the typed value asynchronously within `context`.
    func load(in context: ProviderContext) async throws -> Value
}

extension DataProvider {
    public var watchedPaths: [String] { [] }

    /// Transforms this provider's output while preserving its `watchedPaths`.
    public func map<NewValue: Sendable>(
        cacheTag: String = "map",
        _ transform: @escaping @Sendable (Value) throws -> NewValue
    ) -> MappedDataProvider<Self, NewValue> {
        MappedDataProvider(upstream: self, cacheTag: cacheTag, transform: transform)
    }

    /// Falls back to `secondary` when loading from this provider throws an error
    /// (ideal for live remote stores with checked-in local snapshot fallbacks).
    public func fallback<Secondary: DataProvider>(
        to secondary: Secondary
    ) -> FallbackDataProvider<Self, Secondary> where Secondary.Value == Value {
        FallbackDataProvider(primary: self, secondary: secondary)
    }
}

extension DataProvider {
    /// Filters an array-producing provider's elements.
    public func filter<Element: Sendable>(
        cacheTag: String = "filter",
        _ isIncluded: @escaping @Sendable (Element) -> Bool
    ) -> MappedDataProvider<Self, [Element]> where Value == [Element] {
        map(cacheTag: cacheTag) { $0.filter(isIncluded) }
    }

    /// Sorts an array-producing provider's elements with a comparator closure.
    public func sorted<Element: Sendable>(
        cacheTag: String = "sorted",
        by areInIncreasingOrder: @escaping @Sendable (Element, Element) -> Bool
    ) -> MappedDataProvider<Self, [Element]> where Value == [Element] {
        map(cacheTag: cacheTag) { $0.sorted(by: areInIncreasingOrder) }
    }
}
