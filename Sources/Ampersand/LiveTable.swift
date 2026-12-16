public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Declarative column definition for ``LiveTable``, verifying the field against `Item` via `KeyPath`.
public struct LiveTableColumn<Item: Sendable>: Sendable {
    public let field: String
    public let header: String
    public let sortable: Bool
    public let hideable: Bool
    public let classes: [CSSClass]
    public let badgeStyles: [String: CSSClass]
    public let prefix: String
    public let suffix: String

    public init<V>(
        _ field: String,
        _: KeyPath<Item, V>,
        header: String,
        sortable: Bool = true,
        hideable: Bool = true,
        classes: [CSSClass] = [],
        badgeStyles: [String: CSSClass] = [:],
        prefix: String = "",
        suffix: String = ""
    ) {
        self.field = field
        self.header = header
        self.sortable = sortable
        self.hideable = hideable
        self.classes = classes
        self.badgeStyles = badgeStyles
        self.prefix = prefix
        self.suffix = suffix
    }
}

/// Declarative multi-select faceted filter popover for ``LiveTable`` using the native W3C Popover API.
public struct LiveTableFacet: Sendable, Hashable {
    public let field: String
    public let label: String
    public let options: [(value: String, label: String)]

    public init(field: String, label: String, options: [(value: String, label: String)]) {
        self.field = field
        self.label = label
        self.options = options
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.field == rhs.field && lhs.label == rhs.label
            && lhs.options.count == rhs.options.count
            && zip(lhs.options, rhs.options).allSatisfy { $0.value == $1.value && $0.label == $1.label }
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(field)
        hasher.combine(label)
        for opt in options {
            hasher.combine(opt.value)
            hasher.combine(opt.label)
        }
    }
}

/// Complete, zero-custom-JS declarative Data Table component with search, multi-select W3C Popover
/// facets, click-to-sort headers, column-visibility toggles, row checkboxes, and pagination.
public struct LiveTable<Item: Sendable>: HTMLPrimitive {
    public typealias Body = Never

    public let id: String
    public let signalID: String
    public let keyField: String
    public let searchFields: [String]
    public let searchPlaceholder: String
    public let columns: [LiveTableColumn<Item>]
    public let facets: [LiveTableFacet]
    public let pageSizes: [Int]
    public let selectable: Bool
    public let overflow: TableOverflowMode
    public let density: TableDensity
    public let striped: Bool
    public let stickyHeader: Bool
    public let tableClasses: [CSSClass]

    public init(
        id: String,
        signal signalID: String,
        key keyField: String,
        of _: Item.Type = Item.self,
        searchFields: [String] = [],
        searchPlaceholder: String = "Filter rows...",
        columns: [LiveTableColumn<Item>],
        facets: [LiveTableFacet] = [],
        pageSizes: [Int] = [10, 20, 25, 50],
        selectable: Bool = true,
        overflow: TableOverflowMode = .scroll,
        density: TableDensity = .regular,
        striped: Bool = false,
        stickyHeader: Bool = false,
        tableClasses: [CSSClass] = []
    ) {
        self.id = id
        self.signalID = signalID
        self.keyField = keyField
        self.searchFields = searchFields
        self.searchPlaceholder = searchPlaceholder
        self.columns = columns
        self.facets = facets
        self.pageSizes = pageSizes
        self.selectable = selectable
        self.overflow = overflow
        self.density = density
        self.striped = striped
        self.stickyHeader = stickyHeader
        self.tableClasses = tableClasses
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let tbodyID = "\(id)-tbody"
        let templateID = "tpl-\(id)-row"

        var slots: [LiveListBinding.FieldSlot] = []
        var dynClasses: Set<CSSClass> = []
        for col in columns {
            let sel = "[data-es-c='\(col.field)']"
            if col.badgeStyles.isEmpty {
                slots.append(
                    LiveListBinding.FieldSlot(
                        selector: sel,
                        field: col.field,
                        prefix: col.prefix,
                        suffix: col.suffix
                    )
                )
            } else {
                for key in col.badgeStyles.keys.sorted() {
                    if let tok = col.badgeStyles[key] {
                        dynClasses.insert(tok)
                        slots.append(
                            LiveListBinding.FieldSlot(
                                selector: sel,
                                field: col.field,
                                prefix: col.prefix,
                                suffix: col.suffix,
                                classWhenEq: (key, tok)
                            )
                        )
                    }
                }
            }
        }

        if scope.environment[CollectLiveIREnvironmentKey.self] {
            let binding = LiveTableBinding(
                id: id,
                tbodyID: tbodyID,
                templateID: templateID,
                signalID: signalID,
                keyField: keyField,
                searchFields: searchFields,
                hideableCols: columns.filter(\.hideable).map(\.field),
                pageSize: pageSizes.first ?? 10,
                selectable: selectable,
                slots: slots
            )
            session.preferences.contribute(
                LiveIRPreferenceKey.self,
                value: LiveIR(tableBindings: [binding], dynamicClasses: dynClasses)
            )
        }

        renderToolbar(into: &session)
        renderTable(tbodyID: tbodyID, into: &session, scope: scope)
        renderFooter(into: &session)
        renderRowTemplate(templateID: templateID, into: &session, scope: scope)
    }

    private func renderToolbar(into session: inout RenderSession) {
        session.html.openTag("div", attributes: [("data-es-table-toolbar", id)])
        if !searchFields.isEmpty {
            session.html.openTag(
                "input",
                attributes: [
                    ("type", "search"),
                    ("id", "\(id)-search"),
                    ("placeholder", searchPlaceholder),
                    ("autocomplete", "off")
                ]
            )
        }
        for facet in facets {
            let popID = "\(id)-pop-\(facet.field)"
            session.html.openTag("button", attributes: [("type", "button"), ("popovertarget", popID)])
            session.html.appendEscapedText(facet.label)
            session.html.closeTag("button")
            session.html.openTag("div", attributes: [("id", popID), ("popover", "auto")])
            for opt in facet.options {
                session.html.openTag(
                    "button",
                    attributes: [("type", "button"), ("data-es-tfacet", "\(id):\(facet.field):\(opt.value)")]
                )
                session.html.appendEscapedText(opt.label)
                session.html.closeTag("button")
            }
            session.html.closeTag("div")
        }
        let hideable = columns.filter(\.hideable)
        if !hideable.isEmpty {
            let viewPop = "\(id)-pop-view"
            session.html.openTag("button", attributes: [("type", "button"), ("popovertarget", viewPop)])
            session.html.appendEscapedText("View")
            session.html.closeTag("button")
            session.html.openTag("div", attributes: [("id", viewPop), ("popover", "auto")])
            for col in hideable {
                session.html.openTag(
                    "button",
                    attributes: [("type", "button"), ("data-es-tvis", "\(id):\(col.field)")]
                )
                session.html.appendEscapedText(col.header)
                session.html.closeTag("button")
            }
            session.html.closeTag("div")
        }
        session.html.openTag("button", attributes: [("type", "button"), ("id", "\(id)-reset"), ("hidden", nil)])
        session.html.appendEscapedText("Reset")
        session.html.closeTag("button")
        session.html.closeTag("div")
    }

    func renderTable(tbodyID: String, into session: inout RenderSession, scope: RenderScope) {
        let scrollCls = session.emitCSSClassName(for: StructuralClasses.tableScroll, mode: scope.mode)
        switch overflow {
            case .none:
                emitRawTable(tbodyID: tbodyID, into: &session, scope: scope)
            case .scroll, .fit, .bleed:
                var wrapClasses = [scrollCls]
                if overflow == .fit {
                    wrapClasses.append(session.emitCSSClassName(for: StructuralClasses.tableFixed, mode: scope.mode))
                }
                if overflow == .bleed {
                    wrapClasses.append(session.emitCSSClassName(for: StructuralClasses.tableBleed, mode: scope.mode))
                }
                openScrollRegion(classes: wrapClasses.joined(separator: " "), into: &session)
                emitRawTable(tbodyID: tbodyID, into: &session, scope: scope)
                session.html.closeTag("div")
            case .switchable(let switchID, let defaultMode):
                renderSwitchableTableShell(
                    switchID: switchID,
                    defaultMode: defaultMode,
                    scrollCls: scrollCls,
                    tbodyID: tbodyID,
                    into: &session,
                    scope: scope
                )
        }
    }

    private func renderFooter(into session: inout RenderSession) {
        session.html.openTag("div", attributes: [("data-es-table-footer", id)])
        session.html.openTag("span", attributes: [("id", "\(id)-summary")])
        session.html.appendEscapedText("0 of 0 row(s) selected.")
        session.html.closeTag("span")
        session.html.openTag("select", attributes: [("id", "\(id)-size"), ("aria-label", "Rows per page")])
        for sz in pageSizes {
            session.html.openTag("option", attributes: [("value", "\(sz)")])
            session.html.appendEscapedText("\(sz)")
            session.html.closeTag("option")
        }
        session.html.closeTag("select")
        session.html.openTag("span", attributes: [("id", "\(id)-page")])
        session.html.appendEscapedText("Page 1 of 1")
        session.html.closeTag("span")
        for (suffix, label) in [("pg-first", "«"), ("pg-prev", "‹"), ("pg-next", "›"), ("pg-last", "»")] {
            session.html.openTag("button", attributes: [("type", "button"), ("id", "\(id)-\(suffix)")])
            session.html.appendEscapedText(label)
            session.html.closeTag("button")
        }
        session.html.closeTag("div")
    }

    private func renderRowTemplate(templateID: String, into session: inout RenderSession, scope: RenderScope) {
        session.html.openTag("template", attributes: [("id", templateID)])
        session.html.openTag("tr")
        if selectable {
            session.html.openTag("td")
            session.html.openTag("input", attributes: [("type", "checkbox"), ("data-es-tchk", "")])
            session.html.closeTag("td")
        }
        for col in columns {
            var attrs: [(String, String?)] = [("data-es-tcol", "\(id):\(col.field)"), ("data-es-c", col.field)]
            if !col.classes.isEmpty {
                let resolved = col.classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
                    .joined(separator: " ")
                attrs.append(("class", resolved))
            }
            session.html.openTag("td", attributes: attrs)
            session.html.closeTag("td")
        }
        session.html.closeTag("tr")
        session.html.closeTag("template")
    }
}
