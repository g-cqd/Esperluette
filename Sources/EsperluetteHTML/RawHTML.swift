public import EsperluetteCore

/// Trusted raw HTML fragment (e.g., pre-sanitized SVG symbol or rendered Markdown).
public struct RawHTML: HTMLPrimitive {
    public typealias Body = Never
    public let html: String
    public let markdownFallback: String

    public init(_ html: String, markdownFallback: String = "") {
        self.html = html
        self.markdownFallback = markdownFallback
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.html.appendRaw(html)
        if !markdownFallback.isEmpty {
            session.markdown.append(markdownFallback)
        }
    }
}
