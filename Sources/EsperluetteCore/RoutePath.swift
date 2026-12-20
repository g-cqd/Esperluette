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

    /// Formats a site path according to `style`, leaving root (`"/"`) and file-extension paths (`"/404.html"`,
    /// `"/index.md"`, `"/assets/app.js"`) untouched.
    public static func format(_ raw: String, style: URLStyle) -> String {
        let clean = normalize(raw)
        guard style == .trailingSlash, clean != "/" else { return clean }
        let lastSegment = clean.split(separator: "/").last ?? ""
        if lastSegment.contains(".") { return clean }
        return "\(clean)/"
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

    /// Extracts a normalized subpath prefix from a site base URL
    /// (e.g. `"https://g-cqd.github.io/Esperluette"` -> `"/Esperluette"`, `"https://aemi.studio"` -> `""`).
    public static func mountPrefix(fromBaseURL baseURL: String) -> String {
        guard let schemeEnd = baseURL.firstRange(of: "://") else { return "" }
        let afterScheme = baseURL[schemeEnd.upperBound...]
        guard let firstSlash = afterScheme.firstIndex(of: "/") else { return "" }
        let rawPath = String(afterScheme[firstSlash...])
        let clean = normalize(rawPath)
        return clean == "/" ? "" : clean
    }

    /// Mounts a site-relative path beneath `prefix` (no-op when `prefix` is empty or already applied).
    public static func mount(_ path: String, prefix: String) -> String {
        guard !prefix.isEmpty else { return path }
        let cleanPrefix = normalize(prefix)
        guard cleanPrefix != "/" else { return path }
        if path == cleanPrefix || path.hasPrefix("\(cleanPrefix)/") { return path }
        if path == "/" { return "\(cleanPrefix)/" }
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        return "\(cleanPrefix)\(cleanPath)"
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
