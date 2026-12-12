/// Typed HTML `<button type="...">` values.
public enum HTMLButtonType: String, Sendable, Hashable {
    case button
    case submit
    case reset
}

extension HTMLAttribute {
    /// Typed `<button type="...">` attribute (`.type(.button)`, `.type(.submit)`, `.type(.reset)`).
    public static func type(_ kind: HTMLButtonType) -> Self {
        .type(kind.rawValue)
    }

    /// Trailing `aria-label="..."` attribute usable alongside `.role(...)` in element attribute lists.
    public static func ariaLabel(_ value: HTMLTextValue) -> Self {
        .aria(.label, value)
    }

    /// Trailing `aria-label="..."` attribute from a plain `String`.
    public static func ariaLabel(_ value: String) -> Self {
        .aria(.label, .verbatim(value))
    }
}

/// Typed `<button type="...">` element with an explicit leading `type:` parameter matching `input(type:...)`.
public func button(
    type: HTMLButtonType,
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLInteractiveSafeBuilder content: () -> [HTMLTreeEntry]
) -> HTMLPhrasing {
    HTMLPhrasing([
        makeElementEntry(
            tag: "button",
            id: id,
            classes: classes,
            extra: [.type(type)],
            attrs: attrs,
            children: content()
        )
    ])
}

/// Wrapping `<label>` element supporting an embedded `<input>` / `<select>` / `<textarea>` alongside
/// phrasing label text (valid per WHATWG HTML §4.10.4).
public func label(
    for target: String? = nil,
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    let extra: [HTMLAttribute] = target.map { [.for($0)] } ?? []
    return HTMLFlow([
        makeElementEntry(
            tag: "label",
            id: id,
            classes: classes,
            extra: extra,
            attrs: attrs,
            children: content()
        )
    ])
}

/// Typed `<script type="module" src="...">` helper avoiding `rawHTML` for external ES module scripts.
public func moduleScript(src: String, deferLoad: Bool = false) -> HTMLFlow {
    var attrs: [HTMLAttribute] = [.custom("type", "module"), .src(src)]
    if deferLoad { attrs.append(.custom("defer")) }
    return HTMLFlow([
        .element(tag: "script", isVoid: false, isAnchor: false, attributes: attrs, children: [])
    ])
}
