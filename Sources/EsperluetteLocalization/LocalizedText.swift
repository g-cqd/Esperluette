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

extension LocalizedResource {
    /// Resolves this localized resource against the active ``RenderScope``'s `stringCatalogs` and
    /// locale (for example inside `Page.metadata` or helper functions called during rendering).
    public func localized(in locale: LocaleIdentifier? = nil) -> String {
        guard let scope = RenderScope.current else {
            let fallbackLocale = locale ?? .english
            return StringCatalogRegistry().resolve(self, locale: fallbackLocale)
        }
        let targetLocale = locale ?? scope.effectiveLocaleIdentifier
        return scope.environment.stringCatalogs.resolve(self, locale: targetLocale)
    }
}

extension String {
    /// Convenience shorthand resolving a ``LocalizedResource`` against the active ``RenderScope``.
    public static func localized(_ resource: LocalizedResource, in locale: LocaleIdentifier? = nil) -> String {
        resource.localized(in: locale)
    }
}

extension PageMetadata {
    /// Creates ``PageMetadata`` resolving localized title and description resources against the
    /// active ``RenderScope`` locale (or an explicit `locale`).
    public init(
        title: LocalizedResource,
        description: LocalizedResource,
        locale: LocaleIdentifier? = nil,
        canonicalPath: String? = nil,
        openGraphType: String = "website",
        openGraphImage: String? = nil,
        robots: String? = nil,
        jsonLD: [String] = [],
        scripts: [SiteScript] = []
    ) {
        self.init(
            title: title.localized(in: locale),
            description: description.localized(in: locale),
            canonicalPath: canonicalPath,
            openGraphType: openGraphType,
            openGraphImage: openGraphImage,
            robots: robots,
            jsonLD: jsonLD,
            scripts: scripts
        )
    }
}
