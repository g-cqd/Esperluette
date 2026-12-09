public import EsperluetteCSS
public import EsperluetteCore

/// Visual-only text rendered via split CSS hex-escaped `::before`/`::after` pseudo-elements so
/// sensitive contact details (such as a phone number) never appear as raw characters in HTML.
public struct ObfuscatedText: HTMLPrimitive {
    public typealias Body = Never
    public let value: String
    public let ariaLabel: String
    public let token: StyleToken

    public init(_ value: String, ariaLabel: String, token: StyleToken = StyleToken("obf-text", preserveName: true)) {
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
}
