/// A statically-typed, reusable site data store backed by a ``DataProvider``.
///
/// Register stores once on `Site.stores` and read them anywhere via `@Store(MyStore.self)`
/// in pages/views or `Pages(from: MyStore.self)` in route builders.
public protocol SiteStore: Sendable {
    associatedtype Value: Sendable
    associatedtype Provider: DataProvider where Provider.Value == Value

    /// Provider responsible for loading this store's value during site build.
    static var provider: Provider { get }

    /// Fallback value used if the store is read outside a build where it was registered.
    static var defaultValue: Value { get }
}
