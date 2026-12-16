public import AemiCSS
internal import EsperluetteCore

/// Typed HTML `<th scope="...">` values (WHATWG HTML §4.9.10).
public enum HTMLTableHeaderScope: String, Sendable, Hashable {
    case col
    case row
    case colgroup
    case rowgroup
}

/// Typed horizontal cell alignment for tables (`Table`, `TableCell`, `TableHeaderCell`, `MarkdownTable`).
public enum TableCellAlignment: String, Sendable, Hashable {
    case leading = "align-left"
    case center = "align-center"
    case trailing = "align-right"
}

/// Typed text-wrapping strategy inside table cells and containers.
public enum TextWrapping: Sendable, Hashable {
    case normal
    case anywhere
    case nowrap
    case truncate
}

/// Horizontal overflow & presentation mode for a ``Table`` or ``LiveTable``.
///
/// - `.scroll`: Wraps the table in a keyboard-accessible horizontally scrollable container (`.es-table-scroll`).
/// - `.fit`: Keeps the table inside its container (`table-layout: fixed`) and wraps cell content safely.
/// - `.bleed`: Expands the table beyond the prose column into the viewport margin (same technique as `gcqd.fr` wide cards), falling back to horizontal scroll on narrow screens.
/// - `.switchable`: Renders a zero-JS CSS radio/label toolbar switch (matching `gcqd.fr`'s layout switcher) letting the reader toggle between `Scroll`, `Wide` (bleed), and `Compact` (fit) without JavaScript!
/// - `.none`: Emits a bare `<table>` without a scroll container.
public enum TableOverflowMode: Sendable, Hashable {
    case scroll
    case fit
    case bleed
    case switchable(id: String, defaultMode: SwitchableDefault = .scroll)
    case none

    /// Default active view for ``TableOverflowMode/switchable(id:defaultMode:)``.
    public enum SwitchableDefault: String, Sendable, Hashable {
        case scroll
        case wide
        case compact
    }
}

/// Row vertical padding density for tables.
public enum TableDensity: Sendable, Hashable {
    case regular
    case compact
}

/// Scroll axis for ``ScrollView``.
public enum ScrollAxes: Sendable, Hashable {
    case horizontal
    case vertical
    case both
}

/// Typed caption placement for ``Figure`` / ``Table``.
public enum CaptionPlacement: Sendable, Hashable {
    case top
    case bottom
}

/// Typed `<track kind="...">` values for ``Video`` and ``Audio``.
public enum HTMLMediaTrackKind: String, Sendable, Hashable {
    case subtitles
    case captions
    case descriptions
    case chapters
    case metadata
}

/// Shared, preserved semantic CSS class names for structured Esperluette HTML5 primitives & overflow controls.
/// Styled automatically by `EsperluetteTheme`'s `TableStyleSheet` and `OverflowStyleSheet` (also included in `AmpersandThemeBundle`).
public enum StructuralClasses {
    public static let tableShell = CSSClass("es-table-shell", preserveName: true)
    public static let tableBar = CSSClass("es-table-bar", preserveName: true)
    public static let tableSwitch = CSSClass("es-table-switch", preserveName: true)
    public static let tableScroll = CSSClass("es-table-scroll", preserveName: true)
    public static let table = CSSClass("es-table", preserveName: true)
    public static let tableCompact = CSSClass("es-table-compact", preserveName: true)
    public static let tableStriped = CSSClass("es-table-striped", preserveName: true)
    public static let tableStickyHead = CSSClass("es-table-sticky-head", preserveName: true)
    public static let tableStickyCol = CSSClass("es-table-sticky-col", preserveName: true)
    public static let tableFixed = CSSClass("es-table-fixed", preserveName: true)
    public static let tableBleed = CSSClass("es-table-bleed", preserveName: true)

    public static let scrollX = CSSClass("es-scroll-x", preserveName: true)
    public static let scrollY = CSSClass("es-scroll-y", preserveName: true)
    public static let scrollBoth = CSSClass("es-scroll-both", preserveName: true)
    public static let contain = CSSClass("es-contain", preserveName: true)
    public static let wrapAnywhere = CSSClass("es-wrap-anywhere", preserveName: true)
    public static let nowrap = CSSClass("es-nowrap", preserveName: true)
    public static let truncate = CSSClass("es-truncate", preserveName: true)

    public static let alignLeading = CSSClass("align-left", preserveName: true)
    public static let alignCenter = CSSClass("align-center", preserveName: true)
    public static let alignTrailing = CSSClass("align-right", preserveName: true)

    public static let disclosure = CSSClass("es-disclosure", preserveName: true)
    public static let groupBox = CSSClass("es-group-box", preserveName: true)
    public static let labeledList = CSSClass("es-dl", preserveName: true)
    public static let labeledListHorizontal = CSSClass("es-dl-horizontal", preserveName: true)
    public static let labeledListEntry = CSSClass("es-dl-entry", preserveName: true)
    public static let figure = CSSClass("es-figure", preserveName: true)
    public static let headingGroup = CSSClass("es-hgroup", preserveName: true)
}

extension HTMLAttribute {
    /// Typed `<th scope="...">` attribute.
    public static func scope(_ value: HTMLTableHeaderScope) -> Self { .scope(value.rawValue) }
    /// Space-separated list of header cell IDs associated with a `<td>` or `<th>`.
    public static func headers(_ ids: String...) -> Self { .custom("headers", ids.joined(separator: " ")) }
    /// HTML `<col span="...">` / `<colgroup span="...">` attribute.
    public static func span(_ count: Int) -> Self { .custom("span", "\(count)") }
    /// HTML `<option selected>` boolean attribute.
    public static let selected = Self.custom("selected")
    /// HTML `<input checked>` boolean attribute.
    public static let checked = Self.custom("checked")
    /// HTML `<details name="...">` exclusive accordion group name.
    public static func name(_ value: String) -> Self { .custom("name", value) }
    /// HTML `<input list="...">` binding to a `<datalist id="...">`.
    public static func list(_ datalistID: String) -> Self { .custom("list", datalistID) }
    /// HTML `<optgroup label="...">` or `<track label="...">`.
    public static func label(_ value: String) -> Self { .custom("label", value) }
}

// MARK: - Missing Raw HTML5 Shorthands & Typed Cell Overloads

/// HTML5 `<colgroup>` element defining column groups inside a `<table>`.
public func colgroup(
    span: Int? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLTableColBuilder content: () -> [HTMLTreeEntry] = { [] }
) -> HTMLTableContent {
    var extra: [HTMLAttribute] = []
    if let span { extra.append(.span(span)) }
    return HTMLTableContent([
        makeElementEntry(tag: "colgroup", classes: classes, extra: extra, attrs: attrs, children: content())
    ])
}

/// HTML5 void `<col>` element inside `<colgroup>`.
public func col(
    span: Int? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...
) -> HTMLTableCols {
    var extra: [HTMLAttribute] = []
    if let span { extra.append(.span(span)) }
    return HTMLTableCols([makeElementEntry(tag: "col", isVoid: true, classes: classes, extra: extra, attrs: attrs)])
}

/// Phantom tag & builder for `<colgroup>` children (`<col>`).
public enum HTMLTableColsTag: Sendable {}
public typealias HTMLTableCols = HTMLCategory<HTMLTableColsTag>
public typealias HTMLTableColBuilder = HTMLCategoryBuilder<HTMLTableCols>

/// Typed `<th>` shorthand with optional `scope`, `colSpan`, `rowSpan`, and `alignment`.
public func th(
    scope: HTMLTableHeaderScope? = nil,
    colSpan: Int? = nil,
    rowSpan: Int? = nil,
    alignment: TableCellAlignment? = nil,
    wrapping: TextWrapping? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLTableCells {
    let cellClasses = mergeCellClasses(classes, alignment: alignment, wrapping: wrapping)
    let extra = tableCellAttributes(scope: scope, colSpan: colSpan, rowSpan: rowSpan)
    return HTMLTableCells([
        makeElementEntry(tag: "th", classes: cellClasses, extra: extra, attrs: attrs, children: content())
    ])
}

/// Typed `<td>` shorthand with optional `colSpan`, `rowSpan`, `alignment`, and `wrapping`.
public func td(
    colSpan: Int? = nil,
    rowSpan: Int? = nil,
    alignment: TableCellAlignment? = nil,
    wrapping: TextWrapping? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLTableCells {
    let cellClasses = mergeCellClasses(classes, alignment: alignment, wrapping: wrapping)
    let extra = tableCellAttributes(scope: nil, colSpan: colSpan, rowSpan: rowSpan)
    return HTMLTableCells([
        makeElementEntry(tag: "td", classes: cellClasses, extra: extra, attrs: attrs, children: content())
    ])
}

/// HTML5 `<optgroup label="...">` element inside `<select>`.
public func optgroup(
    label: String,
    disabled: Bool = false,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLSelectBuilder content: () -> [HTMLTreeEntry]
) -> HTMLSelectOptions {
    var extra: [HTMLAttribute] = [.label(label)]
    if disabled { extra.append(.disabled) }
    return HTMLSelectOptions([
        makeElementEntry(tag: "optgroup", classes: classes, extra: extra, attrs: attrs, children: content())
    ])
}

/// HTML5 `<datalist id="...">` element providing autocomplete suggestions for `<input list="...">`.
public func datalist(
    id: String,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLSelectBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    HTMLFlow([makeElementEntry(tag: "datalist", id: id, classes: classes, attrs: attrs, children: content())])
}

/// HTML5 `<picture>` container for art-directed `<source>` elements and `<img>` fallback.
public func picture(
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    HTMLFlow([makeElementEntry(tag: "picture", id: id, classes: classes, attrs: attrs, children: content())])
}

/// HTML5 `<audio>` media element.
public func audio(
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    HTMLFlow([makeElementEntry(tag: "audio", id: id, classes: classes, attrs: attrs, children: content())])
}

/// HTML5 void `<track>` element for timed text tracks inside `<video>` or `<audio>`.
public func track(
    src: String,
    kind: HTMLMediaTrackKind = .subtitles,
    srclang: String? = nil,
    label: String? = nil,
    isDefault: Bool = false,
    _ attrs: HTMLAttribute...
) -> HTMLFlow {
    var extra: [HTMLAttribute] = [.src(src), .custom("kind", kind.rawValue)]
    if let srclang { extra.append(.custom("srclang", srclang)) }
    if let label { extra.append(.label(label)) }
    if isDefault { extra.append(.custom("default")) }
    return HTMLFlow([makeElementEntry(tag: "track", isVoid: true, extra: extra, attrs: attrs)])
}

/// HTML5 `<ruby>` annotation container.
public func ruby(
    id: String? = nil,
    classes: ClassList = ClassList(),
    _ attrs: HTMLAttribute...,
    @HTMLInteractiveSafeBuilder content: () -> [HTMLTreeEntry]
) -> HTMLInteractiveSafe {
    HTMLInteractiveSafe([makeElementEntry(tag: "ruby", id: id, classes: classes, attrs: attrs, children: content())])
}

/// HTML5 `<rt>` ruby text annotation.
public func rt(_ text: HTMLTextValue, classes: ClassList = ClassList(), _ attrs: HTMLAttribute...)
    -> HTMLInteractiveSafe
{
    HTMLInteractiveSafe([makeElementEntry(tag: "rt", classes: classes, attrs: attrs, children: [.text(text)])])
}

/// HTML5 `<rp>` ruby parenthesis fallback.
public func rp(_ text: String, classes: ClassList = ClassList(), _ attrs: HTMLAttribute...) -> HTMLInteractiveSafe {
    HTMLInteractiveSafe([
        makeElementEntry(tag: "rp", classes: classes, attrs: attrs, children: [.text(.verbatim(text))])
    ])
}

func mergeCellClasses(
    _ base: ClassList,
    alignment: TableCellAlignment?,
    wrapping: TextWrapping?
) -> ClassList {
    var entries = base.entries
    if let alignment {
        switch alignment {
            case .leading: entries.append(.cssClass(StructuralClasses.alignLeading))
            case .center: entries.append(.cssClass(StructuralClasses.alignCenter))
            case .trailing: entries.append(.cssClass(StructuralClasses.alignTrailing))
        }
    }
    if let wrapping {
        switch wrapping {
            case .normal: break
            case .anywhere: entries.append(.cssClass(StructuralClasses.wrapAnywhere))
            case .nowrap: entries.append(.cssClass(StructuralClasses.nowrap))
            case .truncate: entries.append(.cssClass(StructuralClasses.truncate))
        }
    }
    return ClassList(entries)
}

func tableCellAttributes(
    scope: HTMLTableHeaderScope?,
    colSpan: Int?,
    rowSpan: Int?
) -> [HTMLAttribute] {
    var attrs: [HTMLAttribute] = []
    if let scope { attrs.append(.scope(scope)) }
    if let colSpan, colSpan > 1 { attrs.append(.colspan(colSpan)) }
    if let rowSpan, rowSpan > 1 { attrs.append(.rowspan(rowSpan)) }
    return attrs
}
