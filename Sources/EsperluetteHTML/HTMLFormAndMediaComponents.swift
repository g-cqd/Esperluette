internal import AemiCSS
public import EsperluetteCore

// MARK: - Picker (<label> + <select> + <optgroup> + <option>)

/// Single `<option>` entry inside a ``Picker``.
public struct PickerOption: Sendable, Hashable {
    public let label: String
    public let value: String
    public let disabled: Bool

    public init(_ label: String, value: String? = nil, disabled: Bool = false) {
        self.label = label
        self.value = value ?? label
        self.disabled = disabled
    }
}

/// Option or `<optgroup>` section inside a ``Picker``.
public enum PickerItem: Sendable, Hashable {
    case option(PickerOption)
    case section(label: String, disabled: Bool = false, options: [PickerOption])

    public static func option(_ label: String, value: String? = nil, disabled: Bool = false) -> Self {
        .option(PickerOption(label, value: value, disabled: disabled))
    }
}

/// Result builder for ``Picker`` option lists and `<optgroup>` sections.
@resultBuilder
public enum PickerBuilder {
    public static func buildBlock(_ parts: [PickerItem]...) -> [PickerItem] { parts.flatMap(\.self) }
    public static func buildExpression(_ item: PickerItem) -> [PickerItem] { [item] }
    public static func buildExpression(_ option: PickerOption) -> [PickerItem] { [.option(option)] }
    public static func buildOptional(_ items: [PickerItem]?) -> [PickerItem] { items ?? [] }
    public static func buildEither(first items: [PickerItem]) -> [PickerItem] { items }
    public static func buildEither(second items: [PickerItem]) -> [PickerItem] { items }
    public static func buildArray(_ groups: [[PickerItem]]) -> [PickerItem] { groups.flatMap(\.self) }
}

/// SwiftUI-aligned `<select>` picker with automatic `<optgroup>`, `selected` matching, and optional `<label>`.
public struct Picker: HTMLPrimitive, HTMLPhrasingView {
    public typealias Body = Never
    let entries: [HTMLTreeEntry]

    public init(
        _ labelText: String? = nil,
        id: String,
        name: String? = nil,
        selection: String? = nil,
        required: Bool = false,
        disabled: Bool = false,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @PickerBuilder options: () -> [PickerItem]
    ) {
        var selectExtra: [HTMLAttribute] = []
        if let name { selectExtra.append(.name(name)) }
        if required { selectExtra.append(.required) }
        if disabled { selectExtra.append(.disabled) }

        let children: [HTMLTreeEntry] = options()
            .map { item in
                switch item {
                    case .option(let opt):
                        return Self.makeOption(opt, selected: selection == opt.value)
                    case .section(let title, let groupDisabled, let opts):
                        var gAttrs: [HTMLAttribute] = [.label(title)]
                        if groupDisabled { gAttrs.append(.disabled) }
                        return makeElementEntry(
                            tag: "optgroup",
                            attrs: gAttrs,
                            children: opts.map { Self.makeOption($0, selected: selection == $0.value) }
                        )
                }
            }
        let selectEl = makeElementEntry(
            tag: "select",
            id: id,
            classes: classes,
            extra: selectExtra,
            attrs: attrs,
            children: children
        )
        if let labelText {
            let lbl = makeElementEntry(
                tag: "label",
                attrs: [.for(id)],
                children: [.text(.verbatim(labelText))]
            )
            self.entries = [lbl, selectEl]
        } else {
            self.entries = [selectEl]
        }
    }

    private static func makeOption(_ opt: PickerOption, selected: Bool) -> HTMLTreeEntry {
        var attrs: [HTMLAttribute] = [.value(opt.value)]
        if selected { attrs.append(.selected) }
        if opt.disabled { attrs.append(.disabled) }
        return makeElementEntry(tag: "option", attrs: attrs, children: [.text(.verbatim(opt.label))])
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        for entry in entries { entry.render(into: &session, scope: scope) }
    }
}

// MARK: - ProgressView (<progress>), Gauge (<meter>), HeadingGroup (<hgroup>), RubyAnnotation (<ruby>)

/// SwiftUI-aligned `<progress>` indicator (determinate when `value` is set, indeterminate when `nil`).
public struct ProgressView: HTMLPrimitive, HTMLPhrasingView {
    public typealias Body = Never
    let entries: [HTMLTreeEntry]

    public init(
        _ labelText: String? = nil,
        value: Double? = nil,
        total: Double = 1.0,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        var extra: [HTMLAttribute] = [.max("\(total)")]
        if let value { extra.append(.value("\(value)")) }
        let fallbackText = value.map { "\(Int(($0 / max(total, 0.0001)) * 100))%" } ?? "Loading..."
        let prog = makeElementEntry(
            tag: "progress",
            id: id,
            classes: classes,
            extra: extra,
            attrs: attrs,
            children: [.text(.verbatim(fallbackText))]
        )
        if let labelText, let id {
            let lbl = makeElementEntry(tag: "label", attrs: [.for(id)], children: [.text(.verbatim(labelText))])
            self.entries = [lbl, prog]
        } else if let labelText {
            let lbl = makeElementEntry(tag: "label", children: [.text(.verbatim("\(labelText) ")), prog])
            self.entries = [lbl]
        } else {
            self.entries = [prog]
        }
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        for entry in entries { entry.render(into: &session, scope: scope) }
    }
}

/// SwiftUI-aligned `<meter>` gauge for scalar measurements within a known range.
public struct Gauge: HTMLPrimitive, HTMLPhrasingView {
    public typealias Body = Never
    let entries: [HTMLTreeEntry]

    public init(
        _ labelText: String? = nil,
        value: Double,
        in range: ClosedRange<Double> = 0 ... 1,
        low: Double? = nil,
        high: Double? = nil,
        optimum: Double? = nil,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        var extra: [HTMLAttribute] = [
            .value("\(value)"),
            .min("\(range.lowerBound)"),
            .max("\(range.upperBound)")
        ]
        if let low { extra.append(.custom("low", "\(low)")) }
        if let high { extra.append(.custom("high", "\(high)")) }
        if let optimum { extra.append(.custom("optimum", "\(optimum)")) }
        let meterEl = makeElementEntry(
            tag: "meter",
            id: id,
            classes: classes,
            extra: extra,
            attrs: attrs,
            children: [.text(.verbatim("\(value)"))]
        )
        if let labelText, let id {
            let lbl = makeElementEntry(tag: "label", attrs: [.for(id)], children: [.text(.verbatim(labelText))])
            self.entries = [lbl, meterEl]
        } else if let labelText {
            let lbl = makeElementEntry(tag: "label", children: [.text(.verbatim("\(labelText) ")), meterEl])
            self.entries = [lbl]
        } else {
            self.entries = [meterEl]
        }
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        for entry in entries { entry.render(into: &session, scope: scope) }
    }
}

/// Structured `<hgroup>` pairing a heading with an optional eyebrow and/or subtitle `<p>`.
public struct HeadingGroup: HTMLPrimitive {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(
        _ title: String,
        level: Int = 2,
        eyebrow: String? = nil,
        subtitle: String? = nil,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        let clampedLevel = Swift.min(Swift.max(level, 1), 6)
        var children: [HTMLTreeEntry] = []
        if let eyebrow {
            children.append(makeElementEntry(tag: "p", children: [.text(.verbatim(eyebrow))]))
        }
        children.append(makeElementEntry(tag: "h\(clampedLevel)", children: [.text(.verbatim(title))]))
        if let subtitle {
            children.append(makeElementEntry(tag: "p", children: [.text(.verbatim(subtitle))]))
        }
        var classEntries = classes.entries
        if classEntries.isEmpty { classEntries.append(.cssClass(StructuralClasses.headingGroup)) }
        self.entry = makeElementEntry(
            tag: "hgroup",
            id: id,
            classes: ClassList(classEntries),
            attrs: attrs,
            children: children
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

/// Typed `<ruby>` + `<rp>` + `<rt>` inline annotation (for furigana, pinyin, or glosses).
public struct RubyAnnotation: HTMLPrimitive, HTMLPhrasingView {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(_ base: String, annotation: String, classes: ClassList = ClassList()) {
        self.entry = makeElementEntry(
            tag: "ruby",
            classes: classes,
            children: [
                .text(.verbatim(base)),
                makeElementEntry(tag: "rp", children: [.text(.verbatim("("))]),
                makeElementEntry(tag: "rt", children: [.text(.verbatim(annotation))]),
                makeElementEntry(tag: "rp", children: [.text(.verbatim(")"))])
            ]
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}
