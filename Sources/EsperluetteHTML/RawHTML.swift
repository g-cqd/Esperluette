public import AemiHTML
public import EsperluetteCore

/// Trusted or AST-sanitized raw HTML fragment (e.g., pre-sanitized SVG symbol, rendered Markdown,
/// or untrusted HTML sanitized via `AemiHTML.HTMLSanitizer`).
public struct RawHTML: HTMLPrimitive {
    public typealias Body = Never
    public let html: String
    public let markdownFallback: String

    public init(_ html: String, markdownFallback: String = "") {
        self.html = html
        self.markdownFallback = markdownFallback
    }

    /// Parses and sanitizes untrusted HTML through `AemiHTML.HTMLSanitizer` (mXSS-safe AST allowlist)
    /// before embedding.
    public static func sanitized(
        _ untrustedHTML: String,
        policy: HTMLSanitizer.Policy = .standard,
        markdownFallback: String = ""
    ) -> Self {
        Self(HTMLSanitizer.sanitize(untrustedHTML, policy: policy), markdownFallback: markdownFallback)
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.html.appendRaw(html)
        session.twinRaw(markdownFallback)
    }
}
