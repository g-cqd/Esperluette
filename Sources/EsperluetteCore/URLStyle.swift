/// Controls whether emitted canonical URLs and internal links carry a trailing slash (`"/"`) on non-file routes.
///
/// Static hosts (GitHub Pages, Cloudflare Pages, Nginx, Caddy) store directory routes as `<route>/index.html` and
/// redirect slashless requests (`/about` -> `301`/`308` -> `/about/`). Selecting ``trailingSlash`` aligns every
/// emitted `href`, `<link rel="canonical">`, sitemap `<loc>`, redirect target, and `llms.txt` URL with the
/// directory-index path so navigation incurs zero redirect hops.
public enum URLStyle: Sendable, Hashable {
    /// Emits slashless non-root paths (`"/"`, `"/about"`, `"/fr/about"`). Default for backwards compatibility.
    case none
    /// Emits trailing-slash paths for all non-file routes (`"/"`, `"/about/"`, `"/fr/about/"`), leaving file paths
    /// with an extension (`"/404.html"`, `"/robots.txt"`, `"/assets/app.js"`) untouched.
    case trailingSlash
}
