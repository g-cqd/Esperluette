public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Self-registering live text element.
///
/// Pass a ``Signal`` or ``Derived`` directly — `LiveText` renders initial SSR text, updates
/// `textContent` surgically in the browser, and automatically registers the signal and all
/// upstream formulas into ``LiveIRPreferenceKey``.
public struct LiveText: HTMLPrimitive, HTMLInteractiveSafeView {
    public typealias Body = Never

    public let bindingID: String
    public let initial: String
    public let expr: LiveExprNode
    public let upstream: LiveIR
    public let tag: String
    public let classes: [CSSClass]

    /// Binds directly to a ``Signal`` using its `id` and initial value for SSR.
    public init<V: Encodable & Sendable>(
        _ signal: Signal<V>,
        id: String? = nil,
        initial: String? = nil,
        tag: String = "span",
        classes: [CSSClass] = []
    ) {
        self.bindingID = id ?? signal.id
        self.initial = initial ?? signal.initialText
        self.expr = signal.node
        self.upstream = LiveIR(signals: [signal.decl])
        self.tag = tag
        self.classes = classes
    }

    /// Binds directly to a ``Derived`` formula, auto-registering the formula and all upstream signals.
    public init<V: Sendable>(
        _ derived: Derived<V>,
        initial: String,
        id: String? = nil,
        tag: String = "span",
        classes: [CSSClass] = []
    ) {
        self.bindingID = id ?? derived.id
        self.initial = initial
        self.expr = derived.node
        self.upstream = derived.live.dependencyIR
        self.tag = tag
        self.classes = classes
    }

    /// Binds directly to a self-tracking ``LiveExpr``.
    public init(
        _ liveExpr: LiveExpr,
        initial: String,
        id: String,
        tag: String = "span",
        classes: [CSSClass] = []
    ) {
        self.bindingID = id
        self.initial = initial
        self.expr = liveExpr.expr
        self.upstream = liveExpr.dependencyIR
        self.tag = tag
        self.classes = classes
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            var mod = upstream
            mod.merge(LiveIR(bindings: [.text(bindingID: bindingID, expr: expr)]))
            session.preferences.contribute(LiveIRPreferenceKey.self, value: mod)
        }

        var attrs: [(String, String?)] = [("data-es-b", bindingID)]
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        session.html.openTag(tag, attributes: attrs)
        ViewRenderer.render(Text(initial), into: &session, scope: scope)
        session.html.closeTag(tag)
    }
}

/// Self-registering CSS class toggle wrapper.
///
/// Automatically registers upstream signals/formulas and rescues `toggle` in `dynamicClasses` so
/// `AemiCSSOptimizer` never prunes a class toggled on the client.
public struct LiveToggle<Content: View>: HTMLPrimitive {
    public typealias Body = Never

    public let bindingID: String
    public let tag: String
    public let classes: [CSSClass]
    public let toggledClass: CSSClass
    public let initial: Bool
    public let liveExpr: LiveExpr
    public let content: Content

    /// Toggles `toggledClass` when `derived` evaluates to `true`.
    public init(
        when derived: Derived<Bool>,
        toggle toggledClass: CSSClass,
        initial: Bool,
        id: String? = nil,
        tag: String = "div",
        classes: [CSSClass] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.bindingID = id ?? "toggle-\(derived.id)"
        self.tag = tag
        self.classes = classes
        self.toggledClass = toggledClass
        self.initial = initial
        self.liveExpr = derived.live
        self.content = content()
    }

    /// Toggles `toggledClass` when `signal` evaluates to `true`.
    public init(
        when signal: Signal<Bool>,
        toggle toggledClass: CSSClass,
        id: String? = nil,
        tag: String = "div",
        classes: [CSSClass] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.bindingID = id ?? "toggle-\(signal.id)"
        self.tag = tag
        self.classes = classes
        self.toggledClass = toggledClass
        self.initial = signal.initial
        self.liveExpr = signal.live
        self.content = content()
    }

    /// Toggles `toggledClass` when `condition` evaluates to `true`.
    public init(
        when condition: LiveExpr,
        toggle toggledClass: CSSClass,
        initial: Bool,
        id: String,
        tag: String = "div",
        classes: [CSSClass] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.bindingID = id
        self.tag = tag
        self.classes = classes
        self.toggledClass = toggledClass
        self.initial = initial
        self.liveExpr = condition
        self.content = content()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            var mod = liveExpr.dependencyIR
            mod.merge(
                LiveIR(
                    bindings: [.classToggle(bindingID: bindingID, token: toggledClass, when: liveExpr.expr)],
                    dynamicClasses: [toggledClass]
                )
            )
            session.preferences.contribute(LiveIRPreferenceKey.self, value: mod)
        }

        var resolved: [String] = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
        if initial {
            resolved.append(session.emitCSSClassName(for: toggledClass, mode: scope.mode))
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

/// Concise document-delegated `<button>` element with automatic compacted `AemiCSS` classes.
public struct LiveButton: HTMLPrimitive {
    public typealias Body = Never

    public let label: String
    public let handlerID: String
    public let classes: [CSSClass]
    public let data: [(String, String)]
    public let body: LiveStmt

    /// Creates a delegated click `<button>` with zero per-element `addEventListener` boot cost.
    public init(
        _ label: String,
        id handlerID: String,
        classes: [CSSClass] = [],
        data: [(String, String)] = [],
        onClick body: LiveStmt
    ) {
        self.label = label
        self.handlerID = handlerID
        self.classes = classes
        self.data = data
        self.body = body
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let handler = LiveDelegatedHandler(handlerID: handlerID, event: "click", body: body)
        session.preferences.contribute(LiveIRPreferenceKey.self, value: LiveIR(handlers: [handler]))
        var attrs: [(String, String?)] = [("type", "button"), ("data-es-on-click", handlerID)]
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        for (k, v) in data {
            attrs.append(("data-\(k)", v))
        }
        session.html.openTag("button", attributes: attrs)
        ViewRenderer.render(Text(label), into: &session, scope: scope)
        session.html.closeTag("button")
    }
}
