/// Metadata about the site, active route, and compile-time typed navigation hierarchy.
public struct RouteContext: Sendable, Hashable {
    public let siteHost: String
    public let siteBaseURL: String
    public let path: String
    public let basePath: String
    public let locale: LocaleIdentifier
    public let defaultLocale: LocaleIdentifier
    public let localePrefixStrategy: LocalePrefixStrategy
    public let urlStyle: URLStyle
    public let alternateLocales: [LocaleIdentifier: String]
    /// Ordered ancestors from outermost parent to immediate parent (excluding the current page).
    public let ancestors: [NavigationCrumb]
    /// Runtime identity of the rendered ``Page`` type for compile-time typed active/subtree checks.
    public let pageTypeID: ObjectIdentifier?

    public init(
        siteHost: String,
        siteBaseURL: String,
        path: String,
        basePath: String? = nil,
        locale: LocaleIdentifier = .english,
        defaultLocale: LocaleIdentifier = .english,
        localePrefixStrategy: LocalePrefixStrategy = .omitDefault,
        urlStyle: URLStyle = .none,
        alternateLocales: [LocaleIdentifier: String] = [:],
        ancestors: [NavigationCrumb] = [],
        pageTypeID: ObjectIdentifier? = nil
    ) {
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.path = urlStyle == .trailingSlash ? RoutePath.format(path, style: .trailingSlash) : path
        self.basePath = RoutePath.normalize(
            basePath
                ?? Self.stripLocalePrefix(
                    path,
                    locale: locale,
                    defaultLocale: defaultLocale,
                    strategy: localePrefixStrategy
                )
        )
        self.locale = locale
        self.defaultLocale = defaultLocale
        self.localePrefixStrategy = localePrefixStrategy
        self.urlStyle = urlStyle
        self.alternateLocales =
            urlStyle == .trailingSlash
            ? alternateLocales.mapValues { RoutePath.format($0, style: .trailingSlash) }
            : alternateLocales
        self.ancestors = ancestors
        self.pageTypeID = pageTypeID
    }

    /// Whether the current route is rendered in the site's default locale.
    public var isDefaultLocale: Bool { locale == defaultLocale }

    /// Canonical normalized emitted path (`"/"` for root, otherwise without trailing slash).
    public var normalizedPath: String { RoutePath.normalize(path) }

    /// Full canonical URL (`"\(siteBaseURL)\(path)"`).
    public var canonicalURL: String { "\(siteBaseURL)\(path)" }

    /// Normalized subpath mount prefix derived from ``siteBaseURL`` (`""` for root-hosted sites,
    /// `"/Esperluette"` for GitHub Pages project sites like `https://g-cqd.github.io/Esperluette`).
    public var mountPrefix: String { RoutePath.mountPrefix(fromBaseURL: siteBaseURL) }

    /// Mounts a site-relative path beneath ``mountPrefix`` (no-op for root-hosted sites).
    public func mountedPath(_ relativePath: String) -> String {
        RoutePath.mount(relativePath, prefix: mountPrefix)
    }

    /// Resolves a site-relative path (`"/assets/og/home-en.png"`) against ``siteBaseURL``,
    /// returning already-absolute `http://`/`https://` URLs unchanged.
    public func absoluteURL(_ pathOrURL: String) -> String {
        if pathOrURL.hasPrefix("https://") || pathOrURL.hasPrefix("http://") { return pathOrURL }
        let normalized = pathOrURL.hasPrefix("/") ? pathOrURL : "/\(pathOrURL)"
        return "\(siteBaseURL)\(normalized)"
    }

    /// Resolves an OpenGraph card filename (`"home-en.png"`) under `/assets/og/` against ``siteBaseURL``.
    public func openGraphImage(_ filename: String) -> String {
        absoluteURL("/assets/og/\(filename)")
    }

    /// Whether the current route is the site root (`"/"` or localized root `"/fr/"`).
    public var isRoot: Bool { basePath == "/" }

    /// Emitted root path (`"/"`, `"/en/"`, or `"/fr/"`) for the active locale.
    public var homeHref: String {
        Self.localizedPath(
            "/",
            locale: locale,
            defaultLocale: defaultLocale,
            strategy: localePrefixStrategy,
            urlStyle: urlStyle
        )
    }

    /// Emitted root path for an explicit target locale.
    public func homeHref(locale target: LocaleIdentifier) -> String {
        Self.localizedPath(
            "/",
            locale: target,
            defaultLocale: defaultLocale,
            strategy: localePrefixStrategy,
            urlStyle: urlStyle
        )
    }

    /// Immediate navigation parent. Returns the deepest ancestor when nested inside a `RouteNode`,
    /// an implicit root crumb for top-level subpages, or `nil` on the root page.
    public var parent: NavigationCrumb? {
        if let deepest = ancestors.last { return deepest }
        guard !isRoot else { return nil }
        return NavigationCrumb(path: homeHref, basePath: "/", isLocalized: true)
    }

    // MARK: - Strongly Typed Link Resolution

    /// Resolves a static ``Page`` type to its URL, respecting `P.isLocalized`, ``urlStyle``, and the active (or target) locale.
    public func href<P: Page>(_ page: P.Type, locale target: LocaleIdentifier? = nil) -> String {
        let resolvedLocale = target ?? locale
        guard P.isLocalized else { return RoutePath.format(P.routePath, style: urlStyle) }
        return Self.localizedPath(
            P.routePath,
            locale: resolvedLocale,
            defaultLocale: defaultLocale,
            strategy: localePrefixStrategy,
            urlStyle: urlStyle
        )
    }

    /// Resolves a static ``Page`` type together with one of its compile-time typed ``PageAnchor`` cases.
    public func href<P: Page>(
        _ page: P.Type,
        anchor: P.Anchor,
        locale target: LocaleIdentifier? = nil
    ) -> String {
        "\(href(page, locale: target))#\(anchor.rawValue)"
    }

    /// Resolves any strongly-typed ``SiteRoute`` value, respecting `route.isLocalized`, ``urlStyle``, and `route.fragment`.
    public func href<R: SiteRoute>(_ route: R, locale target: LocaleIdentifier? = nil) -> String {
        let resolvedLocale = target ?? locale
        let resolvedPath =
            route.isLocalized
            ? Self.localizedPath(
                route.routePath,
                locale: resolvedLocale,
                defaultLocale: defaultLocale,
                strategy: localePrefixStrategy,
                urlStyle: urlStyle
            )
            : RoutePath.format(route.routePath, style: urlStyle)
        if let fragment = route.fragment, !fragment.isEmpty {
            return "\(resolvedPath)#\(fragment)"
        }
        return resolvedPath
    }

    // MARK: - Strongly Typed Active & Subtree Checks

    /// Returns `true` when the currently rendered page is `page` (by type identity or canonical base path).
    public func isActive<P: Page>(_ page: P.Type) -> Bool {
        if let pageTypeID { return pageTypeID == ObjectIdentifier(P.self) }
        return basePath == RoutePath.normalize(P.routePath)
    }

    /// Returns `true` when the currently rendered route matches the given typed ``SiteRoute``.
    public func isActive<R: SiteRoute>(_ target: R) -> Bool {
        basePath == RoutePath.normalize(target.routePath)
    }

    /// Returns `true` when the currently rendered page is `page` OR has `page` anywhere in ``ancestors``.
    public func isInSubtree<P: Page>(of page: P.Type) -> Bool {
        if isActive(page) { return true }
        let targetID = ObjectIdentifier(P.self)
        let targetBase = RoutePath.normalize(P.routePath)
        return ancestors.contains { crumb in
            if let crumbID = crumb.pageTypeID { return crumbID == targetID }
            return crumb.basePath == targetBase
        }
    }

    // MARK: - Localization & Hierarchy Helpers

    /// Computes a localized route path relative to `defaultLocale`, `strategy`, and `urlStyle`.
    public static func localizedPath(
        _ basePath: String,
        locale: LocaleIdentifier,
        defaultLocale: LocaleIdentifier,
        strategy: LocalePrefixStrategy = .omitDefault,
        urlStyle: URLStyle = .none
    ) -> String {
        let clean = RoutePath.normalize(basePath)
        let raw: String
        if strategy == .omitDefault && locale == defaultLocale {
            raw = clean
        } else {
            let prefix = "/\(locale.languageCode)"
            raw = clean == "/" ? "\(prefix)/" : "\(prefix)\(clean)"
        }
        if raw.hasSuffix("/") && raw != "/" && urlStyle == .none {
            return raw
        }
        return RoutePath.format(raw, style: urlStyle)
    }

    /// Alternate path for a specific target locale, if registered on this route.
    public func alternatePath(for target: LocaleIdentifier) -> String? {
        alternateLocales[target]
    }

    /// Alternate path for `target`, falling back to a compile-time typed `Fallback` page when unlocalized.
    public func alternatePath<Fallback: Page>(
        for target: LocaleIdentifier,
        fallback: Fallback.Type
    ) -> String {
        alternateLocales[target] ?? href(fallback, locale: target)
    }

    /// First registered alternate path whose locale differs from the active locale.
    public var alternatePath: String? {
        alternateLocales
            .filter { $0.key != locale }
            .sorted { $0.key.code < $1.key.code }
            .first?
            .value
    }

    /// Returns a copy of this route context bound to the compile-time ``Page`` type `P`.
    public func withPageType<P: Page>(_: P.Type) -> RouteContext {
        RouteContext(
            siteHost: siteHost,
            siteBaseURL: siteBaseURL,
            path: path,
            basePath: basePath,
            locale: locale,
            defaultLocale: defaultLocale,
            localePrefixStrategy: localePrefixStrategy,
            urlStyle: urlStyle,
            alternateLocales: alternateLocales,
            ancestors: ancestors,
            pageTypeID: ObjectIdentifier(P.self)
        )
    }

    /// Returns a copy of this route context with `crumb` prepended to ``ancestors``.
    public func withPrependedAncestor(_ crumb: NavigationCrumb) -> RouteContext {
        RouteContext(
            siteHost: siteHost,
            siteBaseURL: siteBaseURL,
            path: path,
            basePath: basePath,
            locale: locale,
            defaultLocale: defaultLocale,
            localePrefixStrategy: localePrefixStrategy,
            urlStyle: urlStyle,
            alternateLocales: alternateLocales,
            ancestors: [crumb] + ancestors,
            pageTypeID: pageTypeID
        )
    }

    private static func stripLocalePrefix(
        _ rawPath: String,
        locale: LocaleIdentifier,
        defaultLocale: LocaleIdentifier,
        strategy: LocalePrefixStrategy
    ) -> String {
        let norm = RoutePath.normalize(rawPath)
        guard strategy == .always || locale != defaultLocale else { return norm }
        let prefix = "/\(locale.languageCode)"
        if norm == prefix { return "/" }
        if norm.hasPrefix("\(prefix)/") {
            return String(norm.dropFirst(prefix.count))
        }
        return norm
    }
}
