public import EsperluetteCSS
public import EsperluetteCore

/// Visual-only text rendered via split CSS hex-escaped `::before`/`::after` pseudo-elements so
/// sensitive contact details (such as a phone number) never appear as raw characters in HTML.
/// When `href` is provided (for example `"tel:+33761370107"`), renders an `<a>` whose `href`
/// attribute is encoded as HTML hex character references so browsers open it natively while
/// raw digits remain absent from HTML source.
public struct ObfuscatedText: HTMLPrimitive {
    public typealias Body = Never
    public let value: String
    public let ariaLabel: String
    public let href: String?
    public let token: StyleToken

    public init(
        _ value: String,
        ariaLabel: String,
        href: String? = nil,
        token: StyleToken = StyleToken("obf-text", preserveName: true)
    ) {
        self.value = value
        self.ariaLabel = ariaLabel
        self.href = href
        self.token = token
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        // Non-breaking spaces: the two halves become separate flex items inside `display:flex` parents,
        // and flex items trim a trailing/leading ordinary space (`61 37` would render as `6137`).
        let scalars = Array(value.unicodeScalars.map { $0 == " " ? "\u{00A0}" : $0 })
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

        if let href, !href.isEmpty {
            let className = session.emitClassName(for: token, mode: scope.mode)
            let encodedHref = Self.htmlHexEscape(href)
            var html = "<a href=\"\(encodedHref)\" class=\"\(className)\""
            if !ariaLabel.isEmpty {
                var labelWriter = HTMLWriter()
                labelWriter.appendEscapedAttribute(ariaLabel)
                html += " aria-label=\"\(labelWriter.string)\""
            }
            html += "></a>"
            session.html.appendRaw(html)
            return
        }

        let attrs: [(String, String?)] = ariaLabel.isEmpty ? [] : [("role", "group"), ("aria-label", ariaLabel)]
        let el = Element("span", attributes: attrs, classes: [token])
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

    private static func htmlHexEscape(_ text: String) -> String {
        text.unicodeScalars.map { "&#x\(String($0.value, radix: 16));" }.joined()
    }
}
