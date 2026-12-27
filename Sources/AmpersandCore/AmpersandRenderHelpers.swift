package import AemiCSS
internal import AemiDigest
internal import AemiKernel
package import EsperluetteCore
package import EsperluetteHTML

extension RenderSession {
    mutating func resolvedClassString(_ classes: [CSSClass], mode: RenderMode) -> String {
        classes.map { emitCSSClassName(for: $0, mode: mode) }.joined(separator: " ")
    }

    package mutating func openLiveTag(
        _ tag: String,
        attrs: [(String, String?)],
        classes: [CSSClass],
        mode: RenderMode
    ) {
        var finalAttrs = attrs
        if !classes.isEmpty {
            finalAttrs.append(("class", resolvedClassString(classes, mode: mode)))
        }
        html.openTag(tag, attributes: finalAttrs)
    }

    package mutating func renderEntries(_ entries: [HTMLTreeEntry], scope: RenderScope) {
        for entry in entries {
            entry.render(into: &self, scope: scope)
        }
    }

    mutating func collectTemplateSlots(
        _ entries: [HTMLTreeEntry],
        scope: RenderScope
    ) -> (slots: [LiveListBinding.FieldSlot], childIR: LiveIR, dynClasses: Set<CSSClass>) {
        var tplSession = RenderSession(cssClassMap: cssClassMap)
        tplSession.renderEntries(entries, scope: scope)
        let slots = tplSession.preferences.value(for: LiveListSlotsKey.self)
        let childIR = tplSession.preferences.value(for: LiveIRPreferenceKey.self)
        var dynClasses = childIR.dynamicClasses
        for slot in slots {
            if let cls = slot.classWhenEq?.token { dynClasses.insert(cls) }
        }
        html.appendRaw(tplSession.html.string)
        return (slots, childIR, dynClasses)
    }
}

extension AmpersandKernel {
    package static func base64SHA256(of bytes: [UInt8]) -> String {
        String(decoding: Base64.encode(ContentDigest.sha256(bytes)), as: UTF8.self)
    }
}
