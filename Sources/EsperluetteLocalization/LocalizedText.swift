public import EsperluetteCore
public import EsperluetteHTML

private enum StringCatalogRegistryKey: EnvironmentKey {
    static let defaultValue = StringCatalogRegistry()
}

extension EnvironmentValues {
    public var stringCatalogs: StringCatalogRegistry {
        get { self[StringCatalogRegistryKey.self] }
        set { self[StringCatalogRegistryKey.self] = newValue }
    }
}

/// SwiftUI-like localized text view resolving a ``LocalizedResource`` against the enclosing
/// ``RenderScope``'s locale and ``EnvironmentValues/stringCatalogs``.
public struct LocalizedText: ScopedView {
    public let resource: LocalizedResource

    public init(_ resource: LocalizedResource) {
        self.resource = resource
    }

    public init(_ key: String, table: String = "Localizable", arguments: [LocalizedArgument] = []) {
        self.resource = LocalizedResource(key, table: table, arguments: arguments)
    }

    public func body(in scope: RenderScope) -> Text {
        let resolved = scope.environment.stringCatalogs.resolve(resource, locale: scope.route.locale)
        return Text(resolved)
    }
}
