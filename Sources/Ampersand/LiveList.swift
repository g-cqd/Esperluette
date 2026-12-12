public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Single-source-of-truth, compile-time checked keyed list component.
///
/// Derives the `<template>` row markup, every `FieldSlot`, delegated click handlers, and rescued
/// `AemiCSS` classes directly from one typed ``LiveRow`` builder — eliminating duplicated slot
/// arrays and raw selector strings.
public struct LiveList<Item: Sendable>: HTMLPrimitive {
    public typealias Body = Never

    public let hostID: String
    public let templateID: String
    public let signalID: String
    public let keyField: String
    public let hostClasses: [CSSClass]
    private let rowEntries: [HTMLTreeEntry]

    /// Creates a keyed list bound to `signalID`, verifying every row field against `Item` at compile time.
    public init(
        _ signalID: String,
        hostID: String? = nil,
        templateID: String? = nil,
        key keyField: String,
        of _: Item.Type = Item.self,
        classes hostClasses: [CSSClass] = [],
        @HTMLFlowBuilder row: (LiveRow<Item>) -> [HTMLTreeEntry]
    ) {
        self.signalID = signalID
        self.hostID = hostID ?? signalID
        self.templateID = templateID ?? "tpl-\(signalID)"
        self.keyField = keyField
        self.hostClasses = hostClasses
        self.rowEntries = row(LiveRow<Item>())
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var hostAttrs: [(String, String?)] = [("id", hostID)]
        if !hostClasses.isEmpty {
            let resolved = hostClasses.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
            hostAttrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag("div", attributes: hostAttrs)
        session.html.closeTag("div")

        session.html.openTag("template", attributes: [("id", templateID)])
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            var tplSession = RenderSession(cssClassMap: session.cssClassMap)
            for entry in rowEntries {
                entry.render(into: &tplSession, scope: scope)
            }
            let collectedSlots = tplSession.preferences.value(for: LiveListSlotsKey.self)
            var childIR = tplSession.preferences.value(for: LiveIRPreferenceKey.self)

            var dynClasses = childIR.dynamicClasses
            for s in collectedSlots {
                if let cls = s.classWhenEq?.token { dynClasses.insert(cls) }
            }
            childIR.merge(
                LiveIR(
                    listBindings: [
                        LiveListBinding(
                            hostID: hostID,
                            templateID: templateID,
                            signalID: signalID,
                            keyField: keyField,
                            slots: collectedSlots
                        )
                    ],
                    dynamicClasses: dynClasses
                )
            )
            session.preferences.contribute(LiveIRPreferenceKey.self, value: childIR)
            session.html.appendRaw(tplSession.html.string)
        } else {
            for entry in rowEntries {
                entry.render(into: &session, scope: scope)
            }
        }
        session.html.closeTag("template")
    }
}

/// Typed cell helper passed to ``LiveList``'s row builder.
public struct LiveRow<Item: Sendable>: Sendable {
    public init() {}

    /// Emits a text cell bound to `field` (verified at compile time via `keyPath`).
    public func text<V>(
        _ field: String,
        _: KeyPath<Item, V>,
        tag: String = "span",
        classes: [CSSClass] = [],
        prefix: String = "",
        suffix: String = "",
        fixedDecimals: Int? = nil,
        scale: Double? = nil
    ) -> HTMLFlow {
        let slotID = "f-\(field)"
        let slot = LiveListBinding.FieldSlot(
            selector: "[data-es-s='\(slotID)']",
            field: field,
            prefix: prefix,
            suffix: suffix,
            fixedDecimals: fixedDecimals,
            scale: scale
        )
        return HTMLFlow([
            .view(AnyView(LiveSlotCell(tag: tag, slotID: slotID, classes: classes, slots: [slot], text: "")))
        ])
    }

    /// Emits a status pill bound to `field`, automatically rescuing every conditional `CSSClass` in `when`.
    public func pill<V>(
        _ field: String,
        _: KeyPath<Item, V>,
        tag: String = "span",
        classes: [CSSClass] = [],
        when styles: [String: CSSClass]
    ) -> HTMLFlow {
        let slotID = "p-\(field)"
        let selector = "[data-es-s='\(slotID)']"
        let slots = styles.keys.sorted()
            .compactMap { key -> LiveListBinding.FieldSlot? in
                guard let token = styles[key] else { return nil }
                return LiveListBinding.FieldSlot(
                    selector: selector,
                    field: field,
                    classWhenEq: (key, token)
                )
            }
        return HTMLFlow([
            .view(AnyView(LiveSlotCell(tag: tag, slotID: slotID, classes: classes, slots: slots, text: "")))
        ])
    }

    /// Emits a delegated click `<button>` that dispatches `action` with the row's `idField` payload.
    public func actionButton<V>(
        _ label: String,
        action kind: String,
        id idField: String,
        _: KeyPath<Item, V>,
        datasetAttr: String = "rowId",
        classes: [CSSClass] = []
    ) -> HTMLFlow {
        let slotID = "btn-\(kind)"
        let slot = LiveListBinding.FieldSlot(
            selector: "[data-es-s='\(slotID)']",
            field: idField,
            datasetAttr: datasetAttr
        )
        let handler = LiveDelegatedHandler(
            handlerID: kind,
            event: "click",
            body: .dispatchMutation(kind: kind, payload: [idField: .eventDataset(datasetAttr)])
        )
        let kebabAttr = Self.toDataAttrName(datasetAttr)
        return HTMLFlow([
            .view(
                AnyView(
                    LiveSlotCell(
                        tag: "button",
                        slotID: slotID,
                        classes: classes,
                        extraAttrs: [("type", "button"), ("data-es-on-click", kind), (kebabAttr, "")],
                        slots: [slot],
                        handler: handler,
                        text: label
                    )
                )
            )
        ])
    }

    private static func toDataAttrName(_ camel: String) -> String {
        var out = "data-"
        for ch in camel {
            if ch.isUppercase {
                out.append("-")
                out.append(ch.lowercased())
            } else {
                out.append(ch)
            }
        }
        return out
    }
}

private enum LiveListSlotsKey: PreferenceKey {
    typealias Value = [LiveListBinding.FieldSlot]
    static var defaultValue: [LiveListBinding.FieldSlot] { [] }
    static func reduce(value: inout [LiveListBinding.FieldSlot], nextValue: () -> [LiveListBinding.FieldSlot]) {
        value.append(contentsOf: nextValue())
    }
}

private struct LiveSlotCell: HTMLPrimitive {
    typealias Body = Never

    let tag: String
    let slotID: String
    let classes: [CSSClass]
    var extraAttrs: [(String, String?)] = []
    let slots: [LiveListBinding.FieldSlot]
    var handler: LiveDelegatedHandler?
    let text: String

    func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            session.preferences.contribute(LiveListSlotsKey.self, value: slots)
            if let handler {
                session.preferences.contribute(LiveIRPreferenceKey.self, value: LiveIR(handlers: [handler]))
            }
        }
        var attrs: [(String, String?)] = [("data-es-s", slotID)]
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        attrs.append(contentsOf: extraAttrs)
        session.html.openTag(tag, attributes: attrs)
        if !text.isEmpty {
            ViewRenderer.render(Text(text), into: &session, scope: scope)
        }
        session.html.closeTag(tag)
    }
}
