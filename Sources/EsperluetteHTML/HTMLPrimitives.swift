public import EsperluetteCSS
public import EsperluetteCore

/// Escaped text node (and Markdown twin contribution).
public struct Text: HTMLPrimitive {
    public typealias Body = Never
    public let content: String

    public init(_ content: String) {
        self.content = content
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.html.appendEscapedText(content)
        session.markdown.append(content)
    }
}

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

/// Semantic heading (`<h1>` through `<h6>`) with Markdown twin emission.
public struct Heading<Content: View>: HTMLPrimitive {
    public typealias Body = Never
    public let level: Int
    public let id: String?
    public let classes: [StyleToken]
    public let content: Content

    public init(
        _ level: Int,
        id: String? = nil,
        classes: [StyleToken] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.level = min(max(level, 1), 6)
        self.id = id
        self.classes = classes
        self.content = content()
    }

    public init(_ level: Int, _ text: String, id: String? = nil, classes: [StyleToken] = [])
    where Content == Text {
        self.init(level, id: id, classes: classes) { Text(text) }
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var attrs: [(String, String?)] = []
        if let id { attrs.append(("id", id)) }
        session.markdown.append("\n\(String(repeating: "#", count: level)) ")
        let el = Element("h\(level)", attributes: attrs, classes: classes) { content }
        el.renderHTML(into: &session, scope: scope)
        session.markdown.append("\n\n")
    }
}

/// Semantic paragraph (`<p>`).
public struct Paragraph<Content: View>: HTMLPrimitive {
    public typealias Body = Never
    public let classes: [StyleToken]
    public let content: Content

    public init(classes: [StyleToken] = [], @ViewBuilder content: () -> Content) {
        self.classes = classes
        self.content = content()
    }

    public init(_ text: String, classes: [StyleToken] = []) where Content == Text {
        self.init(classes: classes) { Text(text) }
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let el = Element("p", classes: classes) { content }
        el.renderHTML(into: &session, scope: scope)
        session.markdown.append("\n\n")
    }
}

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
        rel: [String] = [],
        classes: [StyleToken] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.href = href
        self.rel = rel
        self.classes = classes
        self.content = content()
    }

    public init(_ label: String, href: String, rel: [String] = [], classes: [StyleToken] = [])
    where Content == Text {
        self.init(href: href, rel: rel, classes: classes) { Text(label) }
    }

    /// Compile-time type-checked link to another ``Page`` in the same site.
    public init<P: Page>(_ label: String, to page: P.Type, classes: [StyleToken] = [])
    where Content == Text {
        self.init(href: P.routePath, classes: classes) { Text(label) }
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

    /// Returns `true` when `href` specifies an HTTP(S) host different from `siteHost`.
    public static func isExternal(href: String, siteHost: String) -> Bool {
        let lower = href.lowercased()
        let remainder: Substring
        if lower.hasPrefix("https://") {
            remainder = lower.dropFirst(8)
        } else if lower.hasPrefix("http://") {
            remainder = lower.dropFirst(7)
        } else {
            return false
        }
        let authority = remainder.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let host = authority.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
        return !host.isEmpty && host != siteHost.lowercased()
    }
}

/// Visual-only text rendered via split CSS hex-escaped `::before`/`::after` pseudo-elements so
/// sensitive contact details (such as a phone number) never appear as raw characters in HTML.
public struct ObfuscatedText: HTMLPrimitive {
    public typealias Body = Never
    public let value: String
    public let ariaLabel: String
    public let token: StyleToken

    public init(_ value: String, ariaLabel: String, token: StyleToken = StyleToken("obf-text")) {
        self.value = value
        self.ariaLabel = ariaLabel
        self.token = token
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let scalars = Array(value.unicodeScalars)
        let mid = scalars.count / 2
        let firstHex = Self.cssHexEscape(scalars[..<mid])
        let secondHex = Self.cssHexEscape(scalars[mid...])
        let rules: [CSSRule] = [
            .styled(
                layer: .components,
                token: token,
                suffix: "::before",
                declarations: [
                    CSSDeclaration("content", "\"\(firstHex)\"")
                ]
            ),
            .styled(
                layer: .components,
                token: token,
                suffix: "::after",
                declarations: [
                    CSSDeclaration("content", "\"\(secondHex)\"")
                ]
            )
        ]
        session.preferences.contribute(StyleSheetPreferenceKey.self, value: rules)
        let el = Element("span", attributes: [("aria-label", ariaLabel)], classes: [token])
        el.renderHTML(into: &session, scope: scope)
    }

    private static func cssHexEscape(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
        scalars.map { scalar in
            // Always terminate with a trailing space per CSS Syntax §4.3.7 so following hex digits
            // cannot merge into the escape sequence.
            "\\\(String(scalar.value, radix: 16)) "
        }
        .joined()
    }
}
