/// Pure path normalization and parent/child joining helpers shared across routing and build steps.
public enum RoutePath {
    /// Normalizes a site path (`"/"` for root, leading `"/"`, no trailing `"/"` on non-root paths).
    public static func normalize(_ raw: String) -> String {
        guard !raw.isEmpty else { return "/" }
        var value = raw.hasPrefix("/") ? raw : "/\(raw)"
        while value.count > 1, value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }

    /// Joins a parent route path with a child segment. If `child` starts with `"/"`, it is treated
    /// as an explicit absolute path; otherwise it is appended beneath `parent`.
    public static func join(_ parent: String, _ child: String) -> String {
        if child.hasPrefix("/") { return normalize(child) }
        let cleanParent = normalize(parent)
        let cleanChild = child.drop(while: { $0 == "/" })
        guard !cleanChild.isEmpty else { return cleanParent }
        let joined = cleanParent == "/" ? "/\(cleanChild)" : "\(cleanParent)/\(cleanChild)"
        return normalize(joined)
    }

    /// Prepends a locale language-code prefix (`"/en"`, `"/fr/about"`) to a normalized path.
    public static func prefixed(_ path: String, locale: LocaleIdentifier) -> String {
        let clean = normalize(path)
        let prefix = "/\(locale.languageCode)"
        return clean == "/" ? prefix : "\(prefix)\(clean)"
    }

    /// Generates locale-prefixed ``RouteAlias`` entries for every locale in `locales` whose prefix
    /// is not already present on `path`.
    public static func localePrefixAliases(
        for path: String,
        locales: [LocaleIdentifier],
        status: Int = 301
    ) -> [RouteAlias] {
        let clean = normalize(path)
        var result: [RouteAlias] = []
        for loc in locales {
            let prefix = "/\(loc.languageCode)"
            if clean == prefix || clean.hasPrefix("\(prefix)/") { continue }
            result.append(RouteAlias(prefixed(clean, locale: loc), status: status, localized: false))
        }
        return result
    }
}
