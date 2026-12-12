public import EsperluetteCore
public import EsperluetteHTML

/// Tierless reactive text node: renders `initial` into SSR HTML inside `<span data-es-b="...">`
/// AND automatically registers a fine-grained `node.data = ...` binding in ``ReactiveIRPreferenceKey``.
public struct ReactiveText: HTMLPrimitive {
    public typealias Body = Never

    public let bindingID: String
    public let initial: String
    public let expr: ReactiveExpr
    public let tag: String

    public init(
        id bindingID: String,
        initial: String,
        expr: ReactiveExpr,
        tag: String = "span"
    ) {
        self.bindingID = bindingID
        self.initial = initial
        self.expr = expr
        self.tag = tag
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.preferences.contribute(
            ReactiveIRPreferenceKey.self,
            value: ReactiveIRModule(bindings: [.text(bindingID: bindingID, expr: expr)])
        )
        session.html.openTag(tag, attributes: [("data-es-b", bindingID)])
        ViewRenderer.render(Text(initial), into: &session, scope: scope)
        session.html.closeTag(tag)
    }
}
