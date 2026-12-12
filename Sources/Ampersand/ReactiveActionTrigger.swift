public import EsperluetteCore
public import EsperluetteHTML

/// Tierless reactive DOM element carrying an O(1) document-delegated event handler (`data-es-on`).
/// Zero per-element `addEventListener` calls run on boot; the single root listener dispatches
/// directly to the compiled statement in `es-kernel.js`.
public struct ReactiveActionTrigger<Content: View>: HTMLPrimitive {
    public typealias Body = Never

    public let tag: String
    public let handler: ReactiveDelegatedHandler
    public let attributes: [(String, String?)]
    public let content: Content

    public init(
        tag: String = "button",
        handler: ReactiveDelegatedHandler,
        attributes: [(String, String?)] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.tag = tag
        self.handler = handler
        self.attributes = attributes
        self.content = content()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.preferences.contribute(
            ReactiveIRPreferenceKey.self,
            value: ReactiveIRModule(handlers: [handler])
        )
        var attrs = attributes
        attrs.append(("data-es-on-\(handler.event)", handler.handlerID))
        session.html.openTag(tag, attributes: attrs)
        ViewRenderer.render(content, into: &session, scope: scope)
        session.html.closeTag(tag)
    }
}
