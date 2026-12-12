public import EsperluetteCore

/// Interactive HTML5 elements (`<canvas>`, `<template>`, wrapping `<label>`, inline `<svg>` icons)
/// and form/popover attributes (`.step`, `.min`, `.max`, `.autocomplete`, `.popover`, `.popoverTarget`).
public func canvas(
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder fallback: () -> [HTMLTreeEntry] = { [] }
) -> HTMLFlow {
    HTMLFlow([makeInteractiveEntry(tag: "canvas", id: id, classes: classes, attrs: attrs, children: fallback())])
}

/// HTML5 `<template>` element holding inert client-side cloning skeletons (zero `innerHTML`!).
public func template(
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    HTMLFlow([makeInteractiveEntry(tag: "template", id: id, classes: classes, attrs: attrs, children: content())])
}

/// Wrapping HTML5 `<label>` element containing both label phrasing text and its nested control
/// (`<input>`, `<select>`, `<textarea>`) without requiring a separate `for="..."` attribute.
public func fieldLabel(
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    HTMLFlow([makeInteractiveEntry(tag: "label", id: id, classes: classes, attrs: attrs, children: content())])
}

extension HTMLAttribute {
    /// HTML `step` attribute for numeric or date/time `<input>` elements (for example, `"0.01"`).
    public static func step(_ value: String) -> Self { .custom("step", value) }
    /// HTML `min` attribute setting the lower bound of a range or numeric `<input>`.
    public static func min(_ value: String) -> Self { .custom("min", value) }
    /// HTML `max` attribute setting the upper bound of a range or numeric `<input>`.
    public static func max(_ value: String) -> Self { .custom("max", value) }
    /// HTML `autocomplete` attribute hinting browser autofill behavior (for example, `"off"` or `"email"`).
    public static func autocomplete(_ value: String) -> Self { .custom("autocomplete", value) }
    /// W3C Popover API `popover` attribute (`"auto"` or `"manual"`).
    public static func popover(_ mode: String = "auto") -> Self { .custom("popover", mode) }
    /// W3C Popover API `popovertarget` attribute binding a `<button>` to a popover element `id`.
    public static func popoverTarget(_ id: String) -> Self { .custom("popovertarget", id) }
}

/// First-class phrasing inline `<svg>` icon primitive usable directly inside `<button>`, `<span>`,
/// `<label>`, and `<a>` without custom per-app wrapper structs.
public struct HTMLInlineSVGIcon: HTMLPrimitive, HTMLPhrasingView {
    public typealias Body = Never

    public let width: Int
    public let height: Int
    public let viewBox: String
    public let strokeWidth: String
    public let ariaHidden: Bool
    public let pathsRaw: String

    public init(
        width: Int = 15,
        height: Int = 15,
        viewBox: String = "0 0 24 24",
        strokeWidth: String = "1.8",
        ariaHidden: Bool = true,
        pathsRaw: String
    ) {
        self.width = width
        self.height = height
        self.viewBox = viewBox
        self.strokeWidth = strokeWidth
        self.ariaHidden = ariaHidden
        self.pathsRaw = pathsRaw
    }

    public func renderHTML(into session: inout RenderSession, scope _: RenderScope) {
        var attrs: [(String, String?)] = [
            ("width", "\(width)"),
            ("height", "\(height)"),
            ("viewBox", viewBox),
            ("fill", "none"),
            ("stroke", "currentColor"),
            ("stroke-width", strokeWidth),
            ("stroke-linecap", "round"),
            ("stroke-linejoin", "round")
        ]
        if ariaHidden { attrs.append(("aria-hidden", "true")) }
        session.html.openTag("svg", attributes: attrs)
        session.html.appendRaw(pathsRaw)
        session.html.closeTag("svg")
    }
}

/// Renders a crisp inline `<svg>` icon usable inside phrasing and interactive contexts (`<button>`, `<span>`, `<a>`).
public func inlineSVG(
    width: Int = 15,
    height: Int = 15,
    viewBox: String = "0 0 24 24",
    strokeWidth: String = "1.8",
    ariaHidden: Bool = true,
    paths: String
) -> HTMLInteractiveSafe {
    HTMLInteractiveSafe([
        .view(
            AnyView(
                HTMLInlineSVGIcon(
                    width: width,
                    height: height,
                    viewBox: viewBox,
                    strokeWidth: strokeWidth,
                    ariaHidden: ariaHidden,
                    pathsRaw: paths
                )
            )
        )
    ])
}

private func makeInteractiveEntry(
    tag: String,
    id: String?,
    classes: ClassList,
    attrs: [HTMLAttribute],
    children: [HTMLTreeEntry]
) -> HTMLTreeEntry {
    var combined: [HTMLAttribute] = []
    if let id { combined.append(.id(id)) }
    if !classes.isEmpty { combined.append(.classes(classes)) }
    combined.append(contentsOf: attrs)
    return .element(tag: tag, isVoid: false, isAnchor: false, attributes: combined, children: children)
}
