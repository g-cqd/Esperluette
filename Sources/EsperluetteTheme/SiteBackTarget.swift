/// Destination strategy for ``SiteBrandLink`` on non-root pages.
public enum SiteBackTarget: Sendable, Hashable {
    /// Navigate one level up to `route.parent` (or the active locale's home route on depth-1 pages).
    case parent
    /// Always navigate straight to the active locale's root route (`"/"` or `"/fr/"`).
    case home
}
