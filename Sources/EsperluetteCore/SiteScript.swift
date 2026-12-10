/// An opt-in JavaScript asset attached to a specific ``Page`` via ``PageMetadata/scripts``.
///
/// Sites remain zero-JS (`script-src 'none'`) globally; ``SiteBuilder`` emits a route-scoped
/// `_headers` (and Cloudflare Worker) CSP override granting only the minimal permissions
/// (`'self'` and/or exact `'sha256-...'` hashes) required by pages that attach scripts.
public enum SiteScript: Sendable, Hashable {
    /// External same-origin script.
    ///
    /// When `content` is supplied, ``SiteBuilder`` emits a content-hashed asset under
    /// `/assets/js/` and adds `integrity="sha256-..."` (Subresource Integrity) automatically.
    /// When `content` is `nil`, `path` is referenced as-is.
    case external(
        path: String,
        content: String? = nil,
        deferLoading: Bool = true,
        isModule: Bool = false
    )

    /// Inline `<script>` whose exact SHA-256 hash is added solely to that route's CSP `script-src`.
    case inline(String, isModule: Bool = false)
}
