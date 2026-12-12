public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Declarative, zero-`innerHTML` keyed-LIS reactive list component:
/// renders BOTH the live `<div id="hostID">` container AND its inert `<template id="templateID">`
/// row skeleton from 100% typed `EsperluetteHTML` views, and automatically registers a
/// ``ReactiveListBinding`` in ``ReactiveIRPreferenceKey`` so `rt.set(signalID, items)` updates
/// the list via O(n log n) Keyed LIS + `moveBefore()` with zero hand-written DOM glue!
public struct ReactiveForEach: HTMLPrimitive {
    public typealias Body = Never

    public let hostID: String
    public let templateID: String
    public let signalID: String
    public let keyField: String
    public let hostClasses: [CSSClass]
    public let slots: [ReactiveListBinding.FieldSlot]
    public let rowTemplate: [HTMLTreeEntry]

    public init(
        hostID: String,
        templateID: String,
        signalID: String,
        keyField: String,
        hostClasses: [CSSClass] = [],
        slots: [ReactiveListBinding.FieldSlot] = [],
        @HTMLFlowBuilder rowTemplate: () -> [HTMLTreeEntry]
    ) {
        self.hostID = hostID
        self.templateID = templateID
        self.signalID = signalID
        self.keyField = keyField
        self.hostClasses = hostClasses
        self.slots = slots
        self.rowTemplate = rowTemplate()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var dynClasses: Set<CSSClass> = []
        for s in slots {
            if let cls = s.classWhenEq?.token { dynClasses.insert(cls) }
        }
        session.preferences.contribute(
            ReactiveIRPreferenceKey.self,
            value: ReactiveIRModule(
                listBindings: [
                    ReactiveListBinding(
                        hostID: hostID,
                        templateID: templateID,
                        signalID: signalID,
                        keyField: keyField,
                        slots: slots
                    )
                ],
                dynamicClasses: dynClasses
            )
        )
        var hostAttrs: [(String, String?)] = [("id", hostID)]
        if !hostClasses.isEmpty {
            let resolved = hostClasses.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
            hostAttrs.append(("class", resolved.joined(separator: " ")))
        }
        session.html.openTag("div", attributes: hostAttrs)
        session.html.closeTag("div")

        session.html.openTag("template", attributes: [("id", templateID)])
        for entry in rowTemplate {
            entry.render(into: &session, scope: scope)
        }
        session.html.closeTag("template")
    }
}
