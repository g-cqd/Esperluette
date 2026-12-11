/// Sendable registry of preloaded ``SiteStore`` values threaded through ``EnvironmentValues``
/// and ``SiteBuildContext``.
public struct SiteStoreRegistry: Sendable {
    private var values: [ObjectIdentifier: any Sendable] = [:]

    public init() {}

    /// Reads the loaded value for `S`, falling back to `S.defaultValue` if not registered.
    public func value<S: SiteStore>(for _: S.Type) -> S.Value {
        guard let boxed = values[ObjectIdentifier(S.self)], let typed = boxed as? S.Value else {
            return S.defaultValue
        }
        return typed
    }

    /// Stores a loaded value for `S`.
    public mutating func set<S: SiteStore>(_ value: S.Value, for _: S.Type) {
        values[ObjectIdentifier(S.self)] = value
    }

    /// Stores a type-erased value by `SiteStore` metatype identifier.
    public mutating func setRaw(_ value: any Sendable, for storeTypeID: ObjectIdentifier) {
        values[storeTypeID] = value
    }

    /// Returns `true` when a value has been loaded for `S`.
    public func contains<S: SiteStore>(_ _: S.Type) -> Bool {
        values[ObjectIdentifier(S.self)] != nil
    }
}

private enum SiteStoreRegistryKey: EnvironmentKey {
    static let defaultValue = SiteStoreRegistry()
}

extension EnvironmentValues {
    /// Loaded ``SiteStore`` values available to `@Store(...)` property wrappers during rendering.
    public var stores: SiteStoreRegistry {
        get { self[SiteStoreRegistryKey.self] }
        set { self[SiteStoreRegistryKey.self] = newValue }
    }
}
