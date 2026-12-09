public import EsperluetteCSS
public import EsperluetteCore

/// Hyperlink (`<a>`) that automatically applies `target="_blank" rel="noopener noreferrer"` to
/// any third-party or cross-domain URL (preserving existing `rel` tokens such as `"me"`).
public struct Link<Content: View>: HTMLPrimitive {
    public typealias Body = Never
    public let href: String
    public let rel: [String]
    public let classes: [StyleToken]
    public let content: Content

    public init(
        href: String,
        classes: [StyleToken] = [],
        rel: [String] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.href = href
        self.classes = classes
        self.rel = rel
        self.content = content()
    }

    public init(_ label: String, href: String, rel: [String] = [], classes: [StyleToken] = [])
    where Content == Text {
        self.href = href
        self.rel = rel
        self.classes = classes
        self.content = Text(label)
    }

    /// Compile-time type-checked link to another ``Page`` in the same site.
    public init<P: Page>(_ label: String, to page: P.Type, classes: [StyleToken] = [])
    where Content == Text {
        self.href = P.routePath
        self.rel = []
        self.classes = classes
        self.content = Text(label)
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let external = Self.isExternal(href: href, siteHost: scope.route.siteHost)
        var attrs: [(String, String?)] = [("href", href)]
        var relTokens = rel
        if external && scope.environment.externalLinkPolicy.openInNewTab {
            attrs.append(("target", "_blank"))
            for required in ["noopener", "noreferrer"] where !relTokens.contains(required) {
                relTokens.append(required)
            }
            session.recordExternalLink(href)
        }
        if !relTokens.isEmpty {
            attrs.append(("rel", relTokens.joined(separator: " ")))
        }
        let el = Element("a", attributes: attrs, classes: classes) { content }
        el.renderHTML(into: &session, scope: scope)
    }

    /// Returns `true` when `href` specifies an HTTP(S) or protocol-relative (`//`) host different from `siteHost`.
    public static func isExternal(href: String, siteHost: String) -> Bool {
        let lower = href.lowercased()
        let remainder: Substring
        if lower.hasPrefix("https://") {
            remainder = lower.dropFirst(8)
        } else if lower.hasPrefix("http://") {
            remainder = lower.dropFirst(7)
        } else if lower.hasPrefix("//") {
            remainder = lower.dropFirst(2)
        } else {
            return false
        }
        let authority = remainder.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let host = authority.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
        return !host.isEmpty && host != siteHost.lowercased()
    }
}
