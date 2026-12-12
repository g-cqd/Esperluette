public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Declarative native HTML5 `<dialog>` modal with zero custom JS — automatically wired to
/// `showModal()`, `Escape` close, focus trapping, and backdrop click-to-dismiss via `es-kernel.js`.
public struct LiveDialog: HTMLPrimitive {
    public typealias Body = Never

    public let id: String
    public let classes: [CSSClass]
    private let bodyEntries: [HTMLTreeEntry]

    public init(
        id: String,
        classes: [CSSClass] = [],
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.id = id
        self.classes = classes
        self.bodyEntries = content()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            session.preferences.contribute(LiveIRPreferenceKey.self, value: LiveIR(hasDialogs: true))
        }
        var attrs: [(String, String?)] = [("id", id), ("data-es-dialog", "1")]
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        session.html.openTag("dialog", attributes: attrs)
        for entry in bodyEntries { entry.render(into: &session, scope: scope) }
        session.html.closeTag("dialog")
    }
}

/// Button that opens (or closes) a ``LiveDialog`` via O(1) document delegation (zero inline JS).
public struct LiveDialogTrigger: HTMLPrimitive {
    public typealias Body = Never

    public enum Action: Sendable {
        case open(String)
        case close(String = "")
    }

    public let label: String
    public let action: Action
    public let classes: [CSSClass]

    public init(_ label: String, action: Action, classes: [CSSClass] = []) {
        self.label = label
        self.action = action
        self.classes = classes
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var attrs: [(String, String?)] = [("type", "button")]
        switch action {
            case .open(let id): attrs.append(("data-es-open-dialog", id))
            case .close(let id): attrs.append(("data-es-close-dialog", id))
        }
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        session.html.openTag("button", attributes: attrs)
        ViewRenderer.render(Text(label), into: &session, scope: scope)
        session.html.closeTag("button")
    }
}

/// Declarative W3C Popover API (`popover="auto"`) container: zero JS required for light-dismiss,
/// top-layer stacking, or `Escape` closing.
public struct LivePopover: HTMLPrimitive {
    public typealias Body = Never

    public let id: String
    public let mode: String
    public let classes: [CSSClass]
    private let bodyEntries: [HTMLTreeEntry]

    public init(
        id: String,
        mode: String = "auto",
        classes: [CSSClass] = [],
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.id = id
        self.mode = mode
        self.classes = classes
        self.bodyEntries = content()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var attrs: [(String, String?)] = [("id", id), ("popover", mode)]
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        session.html.openTag("div", attributes: attrs)
        for entry in bodyEntries { entry.render(into: &session, scope: scope) }
        session.html.closeTag("div")
    }
}

/// Declarative $O(\text{viewport})$ virtualized list backed by `es-kernel.js`'s recycled-DOM
/// `mountVirtualList`, supporting 100,000+ rows with constant memory and `KeyPath`-checked slots.
public struct LiveVirtualList<Item: Sendable>: HTMLPrimitive {
    public typealias Body = Never

    public let signalID: String
    public let viewportID: String
    public let rowHeight: Int
    public let viewportClasses: [CSSClass]
    private let rowEntries: [HTMLTreeEntry]

    public init(
        _ signalID: String,
        viewportID: String? = nil,
        rowHeight: Int = 36,
        of _: Item.Type = Item.self,
        classes viewportClasses: [CSSClass] = [],
        @HTMLFlowBuilder row: (LiveRow<Item>) -> [HTMLTreeEntry]
    ) {
        self.signalID = signalID
        self.viewportID = viewportID ?? "vp-\(signalID)"
        self.rowHeight = rowHeight
        self.viewportClasses = viewportClasses
        self.rowEntries = row(LiveRow<Item>())
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let spacerID = "\(viewportID)-spacer"
        let listID = "\(viewportID)-list"
        let templateID = "tpl-\(signalID)"

        var vpAttrs: [(String, String?)] = [("id", viewportID)]
        if !viewportClasses.isEmpty {
            let resolved = viewportClasses.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
            vpAttrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag("div", attributes: vpAttrs)
        session.html.openTag("div", attributes: [("id", spacerID)])
        session.html.closeTag("div")
        session.html.openTag("div", attributes: [("id", listID)])
        session.html.closeTag("div")
        session.html.closeTag("div")

        session.html.openTag("template", attributes: [("id", templateID)])
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            var tplSession = RenderSession(cssClassMap: session.cssClassMap)
            for entry in rowEntries { entry.render(into: &tplSession, scope: scope) }
            let slots = tplSession.preferences.value(for: LiveListSlotsKey.self)
            var childIR = tplSession.preferences.value(for: LiveIRPreferenceKey.self)
            var dynClasses = childIR.dynamicClasses
            for s in slots {
                if let cls = s.classWhenEq?.token { dynClasses.insert(cls) }
            }
            childIR.merge(
                LiveIR(
                    virtualListBindings: [
                        LiveVirtualListBinding(
                            viewportID: viewportID,
                            spacerID: spacerID,
                            listID: listID,
                            templateID: templateID,
                            signalID: signalID,
                            rowHeight: rowHeight,
                            slots: slots
                        )
                    ],
                    dynamicClasses: dynClasses
                )
            )
            session.preferences.contribute(LiveIRPreferenceKey.self, value: childIR)
            session.html.appendRaw(tplSession.html.string)
        } else {
            for entry in rowEntries { entry.render(into: &session, scope: scope) }
        }
        session.html.closeTag("template")
    }
}

/// Declarative native `<dialog>` command palette (`⌘K` / `Ctrl+K`) wired to
/// ``AmpersandKernel/Features/commandPalette`` with zero custom keyboard/modal boilerplate.
public struct LiveCommandPalette: HTMLPrimitive {
    public typealias Body = Never

    public let id: String
    public let placeholder: String
    public let dialogClasses: [CSSClass]
    public let inputClasses: [CSSClass]
    public let listClasses: [CSSClass]

    public init(
        id: String = "cmd-palette",
        placeholder: String = "Jump to route, create issue, or switch view...",
        dialogClasses: [CSSClass] = [],
        inputClasses: [CSSClass] = [],
        listClasses: [CSSClass] = []
    ) {
        self.id = id
        self.placeholder = placeholder
        self.dialogClasses = dialogClasses
        self.inputClasses = inputClasses
        self.listClasses = listClasses
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            session.preferences.contribute(LiveIRPreferenceKey.self, value: LiveIR(hasDialogs: true))
        }
        var dlgAttrs: [(String, String?)] = [("id", id), ("data-es-dialog", "1"), ("data-es-cmd-palette", id)]
        if !dialogClasses.isEmpty {
            let resolved = dialogClasses.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
            dlgAttrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag("dialog", attributes: dlgAttrs)

        var inpAttrs: [(String, String?)] = [
            ("id", "\(id)-input"),
            ("type", "search"),
            ("placeholder", placeholder),
            ("autocomplete", "off"),
            ("data-es-cmd-input", "1")
        ]
        if !inputClasses.isEmpty {
            let resolved = inputClasses.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
            inpAttrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag("input", attributes: inpAttrs)

        var listAttrs: [(String, String?)] = [("id", "\(id)-list"), ("data-es-cmd-list", "1")]
        if !listClasses.isEmpty {
            let resolved = listClasses.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
            listAttrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag("div", attributes: listAttrs)
        session.html.closeTag("div")
        session.html.closeTag("dialog")
    }
}
