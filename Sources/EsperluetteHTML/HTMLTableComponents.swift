internal import AemiCSS
public import EsperluetteCore

/// Declarative column metadata emitted as `<colgroup><col ...></colgroup>` inside ``Table``.
/// Uses typed `classes` (CSP-safe, zero inline `style=""` attributes).
public struct TableColumnSpec: Sendable {
    public let span: Int
    public let classes: ClassList

    public init(span: Int = 1, classes: ClassList = ClassList()) {
        self.span = max(1, span)
        self.classes = classes
    }
}

private struct TableCellSpec {
    let tag: String
    let scope: HTMLTableHeaderScope?
    let colSpan: Int
    let rowSpan: Int
    let alignment: TableCellAlignment?
    let wrapping: TextWrapping?
    let classes: ClassList

    func makeEntry(attrs: [HTMLAttribute], children: [HTMLTreeEntry]) -> HTMLTreeEntry {
        makeElementEntry(
            tag: tag,
            classes: mergeCellClasses(classes, alignment: alignment, wrapping: wrapping),
            extra: tableCellAttributes(scope: scope, colSpan: colSpan, rowSpan: rowSpan),
            attrs: attrs,
            children: children
        )
    }
}

/// Declarative table header cell (`<th>`) with typed `scope`, `colSpan`, `rowSpan`, `alignment`, and `wrapping`.
public struct TableHeaderCell: HTMLPrimitive {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(
        _ title: HTMLTextValue,
        scope: HTMLTableHeaderScope = .col,
        colSpan: Int = 1,
        rowSpan: Int = 1,
        alignment: TableCellAlignment? = nil,
        wrapping: TextWrapping? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        self.entry = TableCellSpec(
            tag: "th",
            scope: scope,
            colSpan: colSpan,
            rowSpan: rowSpan,
            alignment: alignment,
            wrapping: wrapping,
            classes: classes
        )
        .makeEntry(attrs: attrs, children: [.text(title)])
    }

    @_disfavoredOverload
    public init(
        _ title: String,
        scope: HTMLTableHeaderScope = .col,
        colSpan: Int = 1,
        rowSpan: Int = 1,
        alignment: TableCellAlignment? = nil,
        wrapping: TextWrapping? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        self.entry = TableCellSpec(
            tag: "th",
            scope: scope,
            colSpan: colSpan,
            rowSpan: rowSpan,
            alignment: alignment,
            wrapping: wrapping,
            classes: classes
        )
        .makeEntry(attrs: attrs, children: [.text(.verbatim(title))])
    }

    public init(
        scope: HTMLTableHeaderScope = .col,
        colSpan: Int = 1,
        rowSpan: Int = 1,
        alignment: TableCellAlignment? = nil,
        wrapping: TextWrapping? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.entry = TableCellSpec(
            tag: "th",
            scope: scope,
            colSpan: colSpan,
            rowSpan: rowSpan,
            alignment: alignment,
            wrapping: wrapping,
            classes: classes
        )
        .makeEntry(attrs: attrs, children: content())
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

/// Declarative table data cell (`<td>`) with typed `colSpan`, `rowSpan`, `alignment`, and `wrapping`.
public struct TableCell: HTMLPrimitive {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(
        _ text: HTMLTextValue,
        colSpan: Int = 1,
        rowSpan: Int = 1,
        alignment: TableCellAlignment? = nil,
        wrapping: TextWrapping? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        self.entry = TableCellSpec(
            tag: "td",
            scope: nil,
            colSpan: colSpan,
            rowSpan: rowSpan,
            alignment: alignment,
            wrapping: wrapping,
            classes: classes
        )
        .makeEntry(attrs: attrs, children: [.text(text)])
    }

    @_disfavoredOverload
    public init(
        _ text: String,
        colSpan: Int = 1,
        rowSpan: Int = 1,
        alignment: TableCellAlignment? = nil,
        wrapping: TextWrapping? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...
    ) {
        self.entry = TableCellSpec(
            tag: "td",
            scope: nil,
            colSpan: colSpan,
            rowSpan: rowSpan,
            alignment: alignment,
            wrapping: wrapping,
            classes: classes
        )
        .makeEntry(attrs: attrs, children: [.text(.verbatim(text))])
    }

    public init(
        colSpan: Int = 1,
        rowSpan: Int = 1,
        alignment: TableCellAlignment? = nil,
        wrapping: TextWrapping? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.entry = TableCellSpec(
            tag: "td",
            scope: nil,
            colSpan: colSpan,
            rowSpan: rowSpan,
            alignment: alignment,
            wrapping: wrapping,
            classes: classes
        )
        .makeEntry(attrs: attrs, children: content())
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

/// Declarative table row (`<tr>`) usable inside ``Table`` header, body, and footer sections.
public struct TableRow: HTMLPrimitive {
    public typealias Body = Never
    let entry: HTMLTreeEntry

    public init(
        id: String? = nil,
        classes: ClassList = ClassList(),
        _ attrs: HTMLAttribute...,
        @HTMLTableCellBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.entry = makeElementEntry(tag: "tr", id: id, classes: classes, attrs: attrs, children: content())
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        entry.render(into: &session, scope: scope)
    }
}

extension HTMLCategoryBuilder where Primary == HTMLTableCells {
    public static func buildExpression(_ cell: TableCell) -> [HTMLTreeEntry] { [cell.entry] }
    public static func buildExpression(_ cell: TableHeaderCell) -> [HTMLTreeEntry] { [cell.entry] }
}

extension HTMLCategoryBuilder where Primary == HTMLTableRows {
    public static func buildExpression(_ row: TableRow) -> [HTMLTreeEntry] { [row.entry] }
}

/// SwiftUI-inspired structured HTML5 `<table>` component with automatic `<caption>`, `<colgroup>`,
/// `<thead>`/`<tbody>`/`<tfoot>`, accessible horizontal overflow protection, and optional zero-JS
/// layout switching (`.switchable(id:)` — Scroll / Wide / Fit, matching `gcqd.fr`'s radio switcher).
public struct Table: HTMLPrimitive {
    public typealias Body = Never

    public let id: String?
    public let captionText: HTMLTextValue?
    public let overflow: TableOverflowMode
    public let density: TableDensity
    public let striped: Bool
    public let stickyHeader: Bool
    public let stickyFirstColumn: Bool
    public let columns: [TableColumnSpec]
    public let classes: ClassList
    public let scrollLabel: String?
    let headerEntries: [HTMLTreeEntry]
    let bodyEntries: [HTMLTreeEntry]
    let footerEntries: [HTMLTreeEntry]

    public init(
        id: String? = nil,
        caption: HTMLTextValue? = nil,
        overflow: TableOverflowMode = .scroll,
        density: TableDensity = .regular,
        striped: Bool = false,
        stickyHeader: Bool = false,
        stickyFirstColumn: Bool = false,
        columns: [TableColumnSpec] = [],
        scrollLabel: String? = nil,
        classes: ClassList = ClassList(),
        @HTMLTableRowBuilder header: () -> [HTMLTreeEntry] = { [] },
        @HTMLTableRowBuilder body: () -> [HTMLTreeEntry],
        @HTMLTableRowBuilder footer: () -> [HTMLTreeEntry] = { [] }
    ) {
        self.id = id
        self.captionText = caption
        self.overflow = overflow
        self.density = density
        self.striped = striped
        self.stickyHeader = stickyHeader
        self.stickyFirstColumn = stickyFirstColumn
        self.columns = columns
        self.scrollLabel = scrollLabel
        self.classes = classes
        self.headerEntries = header()
        self.bodyEntries = body()
        self.footerEntries = footer()
    }

    /// Concise shorthand for tables with simple string column headers.
    public init(
        id: String? = nil,
        caption: String? = nil,
        headers: [String],
        overflow: TableOverflowMode = .scroll,
        density: TableDensity = .regular,
        striped: Bool = false,
        stickyHeader: Bool = false,
        stickyFirstColumn: Bool = false,
        columns: [TableColumnSpec] = [],
        scrollLabel: String? = nil,
        classes: ClassList = ClassList(),
        @HTMLTableRowBuilder body: () -> [HTMLTreeEntry],
        @HTMLTableRowBuilder footer: () -> [HTMLTreeEntry] = { [] }
    ) {
        let headerRows: [HTMLTreeEntry] =
            headers.isEmpty
            ? []
            : [
                makeElementEntry(
                    tag: "tr",
                    children: headers.map {
                        makeElementEntry(tag: "th", extra: [.scope(.col)], children: [.text(.verbatim($0))])
                    }
                )
            ]
        // A closure value (not a literal) bypasses the result-builder transform.
        let header: () -> [HTMLTreeEntry] = { headerRows }
        self.init(
            id: id,
            caption: caption.map { .verbatim($0) },
            overflow: overflow,
            density: density,
            striped: striped,
            stickyHeader: stickyHeader,
            stickyFirstColumn: stickyFirstColumn,
            columns: columns,
            scrollLabel: scrollLabel,
            classes: classes,
            header: header,
            body: body,
            footer: footer
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let tableEl = buildTableElement()
        switch overflow {
            case .none:
                tableEl.render(into: &session, scope: scope)
            case .scroll:
                wrapScrollContainer(tableEl, extraClasses: [], scope: scope).render(into: &session, scope: scope)
            case .fit:
                wrapScrollContainer(tableEl, extraClasses: [StructuralClasses.tableFixed], scope: scope)
                    .render(into: &session, scope: scope)
            case .bleed:
                wrapScrollContainer(tableEl, extraClasses: [StructuralClasses.tableBleed], scope: scope)
                    .render(into: &session, scope: scope)
            case .switchable(let switchID, let defaultMode):
                renderSwitchableShell(
                    tableEl,
                    switchID: switchID,
                    defaultMode: defaultMode,
                    into: &session,
                    scope: scope
                )
        }
    }

    private func buildTableElement() -> HTMLTreeEntry {
        var classEntries: [ClassList.Entry] = [.cssClass(StructuralClasses.table)]
        if density == .compact { classEntries.append(.cssClass(StructuralClasses.tableCompact)) }
        if striped { classEntries.append(.cssClass(StructuralClasses.tableStriped)) }
        if stickyHeader { classEntries.append(.cssClass(StructuralClasses.tableStickyHead)) }
        if stickyFirstColumn { classEntries.append(.cssClass(StructuralClasses.tableStickyCol)) }
        if overflow == .fit { classEntries.append(.cssClass(StructuralClasses.tableFixed)) }
        classEntries.append(contentsOf: classes.entries)

        var children: [HTMLTreeEntry] = []
        if let captionText {
            children.append(makeElementEntry(tag: "caption", children: [.text(captionText)]))
        }
        if !columns.isEmpty {
            let cols: [HTMLTreeEntry] = columns.map { spec in
                var attrs: [HTMLAttribute] = []
                if spec.span > 1 { attrs.append(.span(spec.span)) }
                return makeElementEntry(tag: "col", isVoid: true, classes: spec.classes, attrs: attrs)
            }
            children.append(makeElementEntry(tag: "colgroup", children: cols))
        }
        if !headerEntries.isEmpty {
            children.append(makeElementEntry(tag: "thead", children: headerEntries))
        }
        children.append(makeElementEntry(tag: "tbody", children: bodyEntries))
        if !footerEntries.isEmpty {
            children.append(makeElementEntry(tag: "tfoot", children: footerEntries))
        }
        return makeElementEntry(tag: "table", id: id, classes: ClassList(classEntries), children: children)
    }

    private func wrapScrollContainer(
        _ tableEl: HTMLTreeEntry,
        extraClasses: [CSSClass],
        scope: RenderScope
    ) -> HTMLTreeEntry {
        var entries: [ClassList.Entry] = [.cssClass(StructuralClasses.tableScroll)]
        for c in extraClasses { entries.append(.cssClass(c)) }
        let label = scrollLabel ?? captionText?.resolve(in: scope) ?? "Scrollable data table"
        return makeElementEntry(
            tag: "div",
            classes: ClassList(entries),
            attrs: [.tabIndex(0), .role(.region), .aria(.label, .verbatim(label))],
            children: [tableEl]
        )
    }

    private func renderSwitchableShell(
        _ tableEl: HTMLTreeEntry,
        switchID: String,
        defaultMode: TableOverflowMode.SwitchableDefault,
        into session: inout RenderSession,
        scope: RenderScope
    ) {
        let groupName = "es-tbl-\(switchID)"
        let scrollID = "\(groupName)-scroll"
        let wideID = "\(groupName)-wide"
        let fitID = "\(groupName)-fit"

        func radio(_ radioID: String, mode: TableOverflowMode.SwitchableDefault) -> HTMLTreeEntry {
            var attrs: [HTMLAttribute] = [
                .type("radio"),
                .name(groupName),
                .data("es-table-mode", mode.rawValue)
            ]
            if mode == defaultMode { attrs.append(.checked) }
            return makeElementEntry(tag: "input", isVoid: true, id: radioID, attrs: attrs)
        }

        func switchLabel(_ forID: String, text: String, mode: TableOverflowMode.SwitchableDefault) -> HTMLTreeEntry {
            makeElementEntry(
                tag: "label",
                attrs: [.for(forID), .data("es-table-opt", mode.rawValue)],
                children: [.text(.verbatim(text))]
            )
        }

        let bar = makeElementEntry(
            tag: "div",
            classes: ClassList(StructuralClasses.tableBar),
            children: [
                makeElementEntry(
                    tag: "div",
                    classes: ClassList(StructuralClasses.tableSwitch),
                    attrs: [.role(.group), .aria(.label, .verbatim("Table layout"))],
                    children: [
                        switchLabel(scrollID, text: "Scroll", mode: .scroll),
                        switchLabel(wideID, text: "Wide", mode: .wide),
                        switchLabel(fitID, text: "Fit", mode: .compact)
                    ]
                )
            ]
        )

        let shell = makeElementEntry(
            tag: "div",
            classes: ClassList(StructuralClasses.tableShell),
            children: [
                radio(scrollID, mode: .scroll),
                radio(wideID, mode: .wide),
                radio(fitID, mode: .compact),
                bar,
                wrapScrollContainer(tableEl, extraClasses: [], scope: scope)
            ]
        )
        shell.render(into: &session, scope: scope)
    }
}
