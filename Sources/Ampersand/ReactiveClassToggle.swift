public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Tierless reactive class toggle wrapper: renders the initial `CSSClass` (compacted via
/// `session.cssClassMap`), mechanically registers `token` in `ReactiveIRModule.dynamicClasses`
/// so `AemiCSSOptimizer` never prunes it, and emits a fine-grained `classList.toggle` binding.
public struct ReactiveClassToggle<Content: View>: HTMLPrimitive {
    public typealias Body = Never

    public let bindingID: String
    public let tag: String
    public let baseClasses: [CSSClass]
    public let toggledClass: CSSClass
    public let initialActive: Bool
    public let when: ReactiveExpr
    public let content: Content

    public init(
        id bindingID: String,
        tag: String = "div",
        baseClasses: [CSSClass] = [],
        toggle toggledClass: CSSClass,
        initialActive: Bool,
        when: ReactiveExpr,
        @ViewBuilder content: () -> Content
    ) {
        self.bindingID = bindingID
        self.tag = tag
        self.baseClasses = baseClasses
        self.toggledClass = toggledClass
        self.initialActive = initialActive
        self.when = when
        self.content = content()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.preferences.contribute(
            ReactiveIRPreferenceKey.self,
            value: ReactiveIRModule(
                bindings: [.classToggle(bindingID: bindingID, token: toggledClass, when: when)],
                dynamicClasses: [toggledClass]
            )
        )
        var resolved: [String] = baseClasses.map { session.cssClassMap[$0] ?? $0.name }
        if initialActive {
            resolved.append(session.cssClassMap[toggledClass] ?? toggledClass.name)
        }
        var attrs: [(String, String?)] = [("data-es-b", bindingID)]
        if !resolved.isEmpty {
            attrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag(tag, attributes: attrs)
        ViewRenderer.render(content, into: &session, scope: scope)
        session.html.closeTag(tag)
    }
}
