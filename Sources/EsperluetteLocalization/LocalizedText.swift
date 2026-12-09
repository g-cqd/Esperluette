public import EsperluetteCore
public import EsperluetteHTML

private enum StringCatalogRegistryKey: EnvironmentKey {
    static let defaultValue = StringCatalogRegistry()
}

extension EnvironmentValues {
    public var stringCatalogs: StringCatalogRegistry {
        get { self[StringCatalogRegistryKey.self] }
        set {
            self[StringCatalogRegistryKey.self] = newValue
            let snapshot = newValue
            self.localizationResolver = LocalizationResolverBox { key, table, args, locale in
                let resource = LocalizedResource(
                    key,
                    table: table,
                    arguments: args.map { .string($0) }
                )
                return snapshot.resolve(resource, locale: locale)
            }
        }
    }
}

extension Text {
    /// SwiftUI-parity initializer resolving an Xcode-26-style generated ``LocalizedResource`` symbol
    /// against the enclosing ``RenderScope``'s locale.
    public init(_ resource: LocalizedResource) {
        self.init { scope in
            scope.environment.stringCatalogs.resolve(resource, locale: scope.effectiveLocaleIdentifier)
        }
    }
}

extension HTMLTextValue {
    /// Lazily resolves a generated ``LocalizedResource`` symbol against the render scope's locale.
    public static func localized(_ resource: LocalizedResource) -> Self {
        .dynamic { scope in
            scope.environment.stringCatalogs.resolve(resource, locale: scope.effectiveLocaleIdentifier)
        }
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
