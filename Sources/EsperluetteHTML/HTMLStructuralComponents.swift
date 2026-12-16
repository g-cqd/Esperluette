internal import AemiCSS
public import EsperluetteCore

// MARK: - DisclosureGroup (<details> + <summary>)

/// SwiftUI-aligned `<details>` + `<summary>` disclosure component.
/// Guarantees `<summary>` is always emitted first per WHATWG HTML §4.11.1 and supports
/// native HTML5 exclusive accordion groups (`group:`).
public struct DisclosureGroup: HTMLPrimitive {
    public typealias Body = Never

    let entry: HTMLTreeEntry

    public init(
        _ title: HTMLTextValue,
        isExpanded: Bool = false,
        group: String? = nil,
        id: String? = nil,
        classes: ClassList = ClassList(),
        summaryClasses: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let sum = makeElementEntry(tag: "summary", classes: summaryClasses, children: [.text(title)])
        self.entry = Self.build(
            children: [sum] + content(),
            isExpanded: isExpanded,
            group: group,
            id: id,
            classes: classes,
            attrs: attrs
        )
    }

    @_disfavoredOverload
    public init(
        _ title: String,
        isExpanded: Bool = false,
        group: String? = nil,
        id: String? = nil,
        classes: ClassList = ClassList(),
        summaryClasses: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let sum = makeElementEntry(tag: "summary", classes: summaryClasses, children: [.text(.verbatim(title))])
        self.entry = Self.build(
            children: [sum] + content(),
            isExpanded: isExpanded,
            group: group,
            id: id,
            classes: classes,
            attrs: attrs
        )
    }

    public init(
        isExpanded: Bool = false,
        group: String? = nil,
        id: String? = nil,
        classes: ClassList = ClassList(),
        summaryClasses: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry],
        @HTMLFlowBuilder label: () -> [HTMLTreeEntry]
    ) {
        let sum = makeElementEntry(tag: "summary", classes: summaryClasses, children: label())
        self.entry = Self.build(
            children: [sum] + content(),
            isExpanded: isExpanded,
            group: group,
            id: id,
            classes: classes,
            attrs: attrs
        )
    }

    private static func build(
        children: [HTMLTreeEntry],
        isExpanded: Bool,
        group: String?,
        id: String?,
        classes: ClassList,
        attrs: [HTMLAttribute]
    ) -> HTMLTreeEntry {
        var extra: [HTMLAttribute] = []
        if isExpanded { extra.append(.open) }
        if let group { extra.append(.name(group)) }
        var classEntries = classes.entries
        if classEntries.isEmpty {
            classEntries.append(.cssClass(StructuralClasses.disclosure))
        }
        return makeElementEntry(
            tag: "details",
            id: id,
            classes: ClassList(classEntries),
            extra: extra,
            attrs: attrs,
            children: children
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

// MARK: - ScrollView (Overflow-Safe Container)

/// SwiftUI-aligned overflow-safe scrollable container (`<div class="es-scroll-*" tabindex="0" role="region">`).
/// Guarantees wide children (tables, diagrams, code blocks, card strips) stay readable without breaking
/// out of their parent container.
public struct ScrollView: HTMLPrimitive {
    public typealias Body = Never

    let entry: HTMLTreeEntry

    public init(
        _ axes: ScrollAxes = .horizontal,
        label: String? = nil,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let axisClass: CSSClass =
            switch axes {
                case .horizontal: StructuralClasses.scrollX
                case .vertical: StructuralClasses.scrollY
                case .both: StructuralClasses.scrollBoth
            }
        var classEntries: [ClassList.Entry] = [.cssClass(axisClass)]
        classEntries.append(contentsOf: classes.entries)
        var extra: [HTMLAttribute] = [.tabIndex(0)]
        if let label {
            extra.append(.role(.region))
            extra.append(.aria(.label, .verbatim(label)))
        }
        self.entry = makeElementEntry(
            tag: "div",
            id: id,
            classes: ClassList(classEntries),
            extra: extra,
            attrs: attrs,
            children: content()
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

// MARK: - GroupBox (<fieldset> + <legend>)

/// SwiftUI-aligned `<fieldset>` + `<legend>` grouped form/controls section.
public struct GroupBox: HTMLPrimitive {
    public typealias Body = Never

    let entry: HTMLTreeEntry

    public init(
        _ title: HTMLTextValue,
        disabled: Bool = false,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let leg = makeElementEntry(tag: "legend", children: [.text(title)])
        self.entry = Self.build(
            children: [leg] + content(),
            disabled: disabled,
            id: id,
            classes: classes,
            attrs: attrs
        )
    }

    @_disfavoredOverload
    public init(
        _ title: String,
        disabled: Bool = false,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let leg = makeElementEntry(tag: "legend", children: [.text(.verbatim(title))])
        self.entry = Self.build(
            children: [leg] + content(),
            disabled: disabled,
            id: id,
            classes: classes,
            attrs: attrs
        )
    }

    public init(
        disabled: Bool = false,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry],
        @HTMLFlowBuilder label: () -> [HTMLTreeEntry]
    ) {
        let leg = makeElementEntry(tag: "legend", children: label())
        self.entry = Self.build(
            children: [leg] + content(),
            disabled: disabled,
            id: id,
            classes: classes,
            attrs: attrs
        )
    }

    private static func build(
        children: [HTMLTreeEntry],
        disabled: Bool,
        id: String?,
        classes: ClassList,
        attrs: [HTMLAttribute]
    ) -> HTMLTreeEntry {
        var extra: [HTMLAttribute] = []
        if disabled { extra.append(.disabled) }
        var classEntries = classes.entries
        if classEntries.isEmpty { classEntries.append(.cssClass(StructuralClasses.groupBox)) }
        return makeElementEntry(
            tag: "fieldset",
            id: id,
            classes: ClassList(classEntries),
            extra: extra,
            attrs: attrs,
            children: children
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

// MARK: - Figure (<figure> + <figcaption>)

/// Semantic `<figure>` + `<figcaption>` component with top or bottom caption placement.
public struct Figure: HTMLPrimitive {
    public typealias Body = Never

    let entry: HTMLTreeEntry

    public init(
        caption: HTMLTextValue,
        placement: CaptionPlacement = .bottom,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let cap = makeElementEntry(tag: "figcaption", children: [.text(caption)])
        let body = content()
        let children = placement == .top ? ([cap] + body) : (body + [cap])
        self.entry = Self.build(children: children, id: id, classes: classes, attrs: attrs)
    }

    @_disfavoredOverload
    public init(
        caption: String,
        placement: CaptionPlacement = .bottom,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        let cap = makeElementEntry(tag: "figcaption", children: [.text(.verbatim(caption))])
        let body = content()
        let children = placement == .top ? ([cap] + body) : (body + [cap])
        self.entry = Self.build(children: children, id: id, classes: classes, attrs: attrs)
    }

    public init(
        placement: CaptionPlacement = .bottom,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry],
        @HTMLFlowBuilder caption: () -> [HTMLTreeEntry]
    ) {
        let cap = makeElementEntry(tag: "figcaption", children: caption())
        let body = content()
        let children = placement == .top ? ([cap] + body) : (body + [cap])
        self.entry = Self.build(children: children, id: id, classes: classes, attrs: attrs)
    }

    private static func build(
        children: [HTMLTreeEntry],
        id: String?,
        classes: ClassList,
        attrs: [HTMLAttribute]
    ) -> HTMLTreeEntry {
        var classEntries = classes.entries
        if classEntries.isEmpty { classEntries.append(.cssClass(StructuralClasses.figure)) }
        return makeElementEntry(
            tag: "figure",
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

// MARK: - LabeledList / LabeledContent (<dl> + <dt> + <dd>)

/// Layout style for ``LabeledList`` (`<dl>`).
public enum LabeledListStyle: Sendable, Hashable {
    case stacked
    case horizontal
}

/// SwiftUI-aligned `<dt>` + `<dd>` pair wrapped in a WHATWG-valid `<div>` entry inside ``LabeledList``.
public struct LabeledContent: HTMLPrimitive {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(
        _ label: HTMLTextValue,
        value: HTMLTextValue,
        classes: ClassList = ClassList()
    ) {
        self.entry = Self.build(label: [.text(label)], value: [.text(value)], classes: classes)
    }

    @_disfavoredOverload
    public init(
        _ label: String,
        value: String,
        classes: ClassList = ClassList()
    ) {
        self.entry = Self.build(
            label: [.text(.verbatim(label))],
            value: [.text(.verbatim(value))],
            classes: classes
        )
    }

    public init(
        _ label: String,
        classes: ClassList = ClassList(),
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.entry = Self.build(label: [.text(.verbatim(label))], value: content(), classes: classes)
    }

    public init(
        classes: ClassList = ClassList(),
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry],
        @HTMLFlowBuilder label: () -> [HTMLTreeEntry]
    ) {
        self.entry = Self.build(label: label(), value: content(), classes: classes)
    }

    private static func build(
        label: [HTMLTreeEntry],
        value: [HTMLTreeEntry],
        classes: ClassList
    ) -> HTMLTreeEntry {
        var classEntries: [ClassList.Entry] = [.cssClass(StructuralClasses.labeledListEntry)]
        classEntries.append(contentsOf: classes.entries)
        return makeElementEntry(
            tag: "div",
            classes: ClassList(classEntries),
            children: [
                makeElementEntry(tag: "dt", children: label),
                makeElementEntry(tag: "dd", children: value)
            ]
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

extension HTMLCategoryBuilder where Primary == HTMLDescriptionItems {
    public static func buildExpression(_ item: LabeledContent) -> [HTMLTreeEntry] { [item.entry] }
}

/// SwiftUI-aligned `<dl>` container of ``LabeledContent`` key/value pairs.
public struct LabeledList: HTMLPrimitive {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(
        style: LabeledListStyle = .horizontal,
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLDescriptionListBuilder content: () -> [HTMLTreeEntry]
    ) {
        var classEntries: [ClassList.Entry] = [.cssClass(StructuralClasses.labeledList)]
        if style == .horizontal { classEntries.append(.cssClass(StructuralClasses.labeledListHorizontal)) }
        classEntries.append(contentsOf: classes.entries)
        self.entry = makeElementEntry(
            tag: "dl",
            id: id,
            classes: ClassList(classEntries),
            attrs: attrs,
            children: content()
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}
