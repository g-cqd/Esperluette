public import EsperluetteCSS
public import EsperluetteCore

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
