/// Interactive HTML5 elements (`<canvas>`, `<template>`, wrapping `<label>`) and form input
/// attributes (`.step`, `.min`, `.max`, `.autocomplete`) for zero-raw-HTML dynamic apps.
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
