public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Tierless reactive text node: renders `initial` into SSR HTML inside `<span data-es-b="...">`
/// (with optional compacted `AemiCSS` `classes`), conforms to `HTMLPhrasingView` so it nests
/// directly inside `span`/`p`/`h1`/`a`, AND automatically registers a fine-grained binding in
/// ``ReactiveIRPreferenceKey``.
public struct ReactiveText: HTMLPrimitive, HTMLPhrasingView {
    public typealias Body = Never

    public let bindingID: String
    public let initial: String
    public let expr: ReactiveExpr
    public let tag: String
    public let classes: [CSSClass]

    public init(
        id bindingID: String,
        initial: String,
        expr: ReactiveExpr,
        tag: String = "span",
        classes: [CSSClass] = []
    ) {
        self.bindingID = bindingID
        self.initial = initial
        self.expr = expr
        self.tag = tag
        self.classes = classes
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.preferences.contribute(
            ReactiveIRPreferenceKey.self,
            value: ReactiveIRModule(bindings: [.text(bindingID: bindingID, expr: expr)])
        )
        var attrs: [(String, String?)] = [("data-es-b", bindingID)]
        if !classes.isEmpty {
            let resolved = classes.map { session.cssClassMap[$0] ?? $0.name }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        session.html.openTag(tag, attributes: attrs)
        ViewRenderer.render(Text(initial), into: &session, scope: scope)
        session.html.closeTag(tag)
    }
}
