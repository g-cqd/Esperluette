public import EsperluetteCore

/// A compile-time typed route entry displayed inside ``NotFoundPlayground`` (`ls` / `cd`).
public struct NotFoundRouteItem: Sendable, Hashable {
    public let name: String
    public let path: String

    private init(path rawPath: String, name: String?) {
        let normalized = RoutePath.normalize(rawPath)
        self.name = name ?? (normalized == "/" ? "home" : String(normalized.dropFirst()))
        self.path = normalized
    }

    /// Creates a typed route entry from a static ``Page`` type.
    public static func page<P: Page>(_ _: P.Type, name: String? = nil) -> Self {
        Self(path: P.routePath, name: name)
    }

    /// Creates a typed route entry from any ``SiteRoute`` value.
    public static func route<R: SiteRoute>(_ destination: R, name: String? = nil) -> Self {
        Self(path: destination.routePath, name: name)
    }
}
