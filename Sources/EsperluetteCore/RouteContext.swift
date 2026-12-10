/// Metadata about the site and page currently being rendered.
public struct RouteContext: Sendable, Hashable {
    public let siteHost: String
    public let siteBaseURL: String
    public let path: String
    public let locale: LocaleIdentifier
    public let defaultLocale: LocaleIdentifier
    public let alternateLocales: [LocaleIdentifier: String]

    public init(
        siteHost: String,
        siteBaseURL: String,
        path: String,
        locale: LocaleIdentifier = .english,
        defaultLocale: LocaleIdentifier = .english,
        alternateLocales: [LocaleIdentifier: String] = [:]
    ) {
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.path = path
        self.locale = locale
        self.defaultLocale = defaultLocale
        self.alternateLocales = alternateLocales
    }

    /// Whether the current route is rendered in the site's default locale.
    public var isDefaultLocale: Bool { locale == defaultLocale }

    /// Canonical normalized path (`"/"` for root, otherwise without trailing slash).
    public var normalizedPath: String { Self.normalize(path) }

    /// Resolves a base route path (e.g. `"/"`, `"/projects"`) for the active locale.
    public func href(_ basePath: String) -> String {
        href(basePath, locale: locale)
    }

    /// Resolves a base route path for an explicit target locale.
    public func href(_ basePath: String, locale target: LocaleIdentifier) -> String {
        Self.localizedPath(basePath, locale: target, defaultLocale: defaultLocale)
    }

    /// Computes a localized route path relative to `defaultLocale`.
    public static func localizedPath(
        _ basePath: String,
        locale: LocaleIdentifier,
        defaultLocale: LocaleIdentifier
    ) -> String {
        let clean = normalize(basePath)
        if locale == defaultLocale { return clean }
        let prefix = "/\(locale.languageCode)"
        return clean == "/" ? "\(prefix)/" : "\(prefix)\(clean)"
    }

    /// Returns `true` when the current route matches `basePath` (in either default or localized form).
    public func isActive(_ basePath: String) -> Bool {
        let current = normalizedPath
        let target = Self.normalize(basePath)
        return current == target || current == Self.normalize(href(basePath))
    }

    /// Returns `true` when the current route matches any of the supplied base paths.
    public func isActive(anyOf basePaths: String...) -> Bool {
        basePaths.contains { isActive($0) }
    }

    /// Alternate path for a specific target locale, if registered on this route.
    public func alternatePath(for target: LocaleIdentifier) -> String? {
        alternateLocales[target]
    }

    /// First registered alternate path whose locale differs from the active locale.
    public var alternatePath: String? {
        alternateLocales
            .filter { $0.key != locale }
            .sorted { $0.key.code < $1.key.code }
            .first?
            .value
    }

    private static func normalize(_ raw: String) -> String {
        guard !raw.isEmpty else { return "/" }
        if raw.count > 1, raw.hasSuffix("/") { return String(raw.dropLast()) }
        return raw
    }
}
