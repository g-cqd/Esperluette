public import AemiCSS
public import EsperluetteCore

/// Visual-only text rendered via split CSS hex-escaped `::before`/`::after` pseudo-elements so
/// sensitive contact details never appear as raw characters in HTML.
public struct ObfuscatedText: HTMLPrimitive {
    public typealias Body = Never
    public let value: String
    public let ariaLabel: String
    public let href: String?
    public let cssClass: CSSClass

    public init(
        _ value: String,
        ariaLabel: String,
        href: String? = nil,
        cssClass: CSSClass = CSSClass("obf-text", preserveName: true)
    ) {
        self.value = value
        self.ariaLabel = ariaLabel
        self.href = href
        self.cssClass = cssClass
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let scalars = Array(value.unicodeScalars.map { $0 == " " ? "\u{00A0}" : $0 })
        let mid = scalars.count / 2
        let firstHex = Self.cssHexEscape(scalars[..<mid])
        let secondHex = Self.cssHexEscape(scalars[mid...])
        let sheet = StyleSheet {
            Layer(.components) {
                Rule(cssClass) {
                    Before { custom("content", "\"\(firstHex)\"") }
                    After { custom("content", "\"\(secondHex)\"") }
                }
            }
        }
        session.appendComponentStyleSheet(sheet)

        let className = session.emitCSSClassName(for: cssClass, mode: scope.mode)
        if let href, !href.isEmpty {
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

        var attrs: [(String, String?)] = [("class", className)]
        if !ariaLabel.isEmpty {
            attrs.append(("role", "group"))
            attrs.append(("aria-label", ariaLabel))
        }
        session.html.openTag("span", attributes: attrs)
        session.html.closeTag("span")
    }

    private static func cssHexEscape(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
        scalars.map { "\\\(String($0.value, radix: 16)) " }.joined()
    }

    private static func htmlHexEscape(_ text: String) -> String {
        text.unicodeScalars.map { "&#x\(String($0.value, radix: 16));" }.joined()
    }
}
