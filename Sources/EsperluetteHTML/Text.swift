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
