public import EsperluetteCSS
public import EsperluetteCore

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
