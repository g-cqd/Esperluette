/// Composable rule that generates ``RouteAlias`` redirects for emitted pages during site build.
public struct RouteAliasGenerator: Sendable {
    public let generate: @Sendable (RouteAliasContext) -> [RouteAlias]

    public init(_ generate: @escaping @Sendable (RouteAliasContext) -> [RouteAlias]) {
        self.generate = generate
    }

    /// Propagates every ancestor's aliases onto nested children beneath it.
    ///
    /// Example: `CVPage` at `"/about"` with alias `"/cv"` and child `CVATSPage` at `@Page("ats", parent: CVPage.self)`
    /// (`"/about/ats"`) automatically produces `"/cv/ats" -> "/about/ats"` (and `"/fr/cv/ats" -> "/fr/about/ats"`).
    public static let inheritParentAliases = RouteAliasGenerator { ctx in
        var emitted: [RouteAlias] = []
        for (idx, ancestor) in ctx.ancestors.enumerated() where !ancestor.aliases.isEmpty {
            let isImmediateParent = idx == ctx.ancestors.count - 1
            let suffix: String?
            if isImmediateParent, let seg = ctx.relativeSegment, !seg.isEmpty {
                suffix = seg
            } else {
                let prefix = ancestor.basePath == "/" ? "/" : "\(ancestor.basePath)/"
                if ctx.basePath.hasPrefix(prefix) {
                    suffix = String(ctx.basePath.dropFirst(prefix.count))
                } else {
                    suffix = nil
                }
            }
            guard let suffix, !suffix.isEmpty else { continue }
            for alias in ancestor.aliases {
                emitted.append(
                    RouteAlias(
                        RoutePath.join(alias.path, suffix),
                        status: alias.status,
                        localized: alias.localized && ctx.isLocalized
                    )
                )
            }
        }
        return emitted
    }

    /// Ensures every path on a multilingual site works with any supported locale prefix:
    /// - Under ``LocalePrefixStrategy/omitDefault``: emits default-locale prefixed redirects
    ///   (e.g. `"/en" -> "/"`, `"/en/about" -> "/about"`), and emits every supported locale prefix
    ///   for unlocalized pages (e.g. `"/en/archive" -> "/archive"`, `"/fr/archive" -> "/archive"`).
    /// - Under ``LocalePrefixStrategy/always``: redirects unprefixed paths (`"/"`, `"/about"`) to
    ///   the default locale's canonical prefixed URL (`"/en/"`, `"/en/about"`).
    public static let localePrefixes = RouteAliasGenerator { ctx in
        guard ctx.supportedLocales.count > 1 else { return [] }
        guard ctx.isLocalized else {
            return RoutePath.localePrefixAliases(for: ctx.basePath, locales: ctx.supportedLocales)
        }
        guard ctx.locale == ctx.defaultLocale else { return [] }
        switch ctx.localePrefixStrategy {
            case .omitDefault:
                let prefixed = RoutePath.prefixed(ctx.basePath, locale: ctx.defaultLocale)
                return [RouteAlias(prefixed, status: 301, localized: false)]
            case .always:
                return [RouteAlias(ctx.basePath, status: 301, localized: false)]
        }
    }

    /// Generates top-level shorthand aliases by stripping a leading path prefix
    /// (e.g. `"/lab/pasitea"` -> `"/pasitea"`).
    public static func stripPrefix(
        _ prefix: String,
        status: Int = 301,
        localized: Bool = true
    ) -> RouteAliasGenerator {
        let normPrefix = RoutePath.normalize(prefix)
        let matchPrefix = normPrefix == "/" ? "/" : "\(normPrefix)/"
        return RouteAliasGenerator { ctx in
            guard ctx.basePath.hasPrefix(matchPrefix) else { return [] }
            let remainder = String(ctx.basePath.dropFirst(matchPrefix.count))
            guard !remainder.isEmpty else { return [] }
            return [RouteAlias("/\(remainder)", status: status, localized: localized)]
        }
    }
}
