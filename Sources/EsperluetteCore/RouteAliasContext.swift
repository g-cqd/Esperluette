/// Metadata supplied to a ``RouteAliasGenerator`` when expanding redirect aliases for an emitted page.
public struct RouteAliasContext: Sendable, Hashable {
    /// Canonical base path without locale prefix (e.g. `"/about/ats"`).
    public let basePath: String
    /// Canonical emitted path for the active locale (e.g. `"/fr/about/ats"`).
    public let path: String
    /// Active locale of the emitted page.
    public let locale: LocaleIdentifier
    /// Site's default locale.
    public let defaultLocale: LocaleIdentifier
    /// All locales supported by the site.
    public let supportedLocales: [LocaleIdentifier]
    /// Canonical locale prefix strategy configured for the site.
    public let localePrefixStrategy: LocalePrefixStrategy
    /// Whether this page is localized across site locales.
    public let isLocalized: Bool
    /// Aliases declared directly on the page.
    public let declaredAliases: [RouteAlias]
    /// Ordered ancestors from outermost parent to immediate parent.
    public let ancestors: [NavigationCrumb]
    /// Relative child segment when composed beneath its parent (e.g. `"ats"`), if any.
    public let relativeSegment: String?

    public init(
        basePath: String,
        path: String,
        locale: LocaleIdentifier,
        defaultLocale: LocaleIdentifier,
        supportedLocales: [LocaleIdentifier] = [],
        localePrefixStrategy: LocalePrefixStrategy = .omitDefault,
        isLocalized: Bool,
        declaredAliases: [RouteAlias],
        ancestors: [NavigationCrumb],
        relativeSegment: String?
    ) {
        self.basePath = basePath
        self.path = path
        self.locale = locale
        self.defaultLocale = defaultLocale
        self.supportedLocales = supportedLocales.isEmpty ? [defaultLocale] : supportedLocales
        self.localePrefixStrategy = localePrefixStrategy
        self.isLocalized = isLocalized
        self.declaredAliases = declaredAliases
        self.ancestors = ancestors
        self.relativeSegment = relativeSegment
    }
}
