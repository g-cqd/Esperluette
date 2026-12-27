internal import AemiCSS
internal import EsperluetteCore
internal import EsperluetteHTML

extension LiveTable {
    func openScrollRegion(classes: String, into session: inout RenderSession) {
        session.html.openTag(
            "div",
            attributes: [
                ("class", classes),
                ("tabindex", "0"),
                ("role", "region"),
                ("aria-label", "Scrollable data table")
            ]
        )
    }

    func emitRawTable(tbodyID: String, into session: inout RenderSession, scope: RenderScope) {
        var tableClassTokens: [CSSClass] = [StructuralClasses.table]
        if density == .compact { tableClassTokens.append(StructuralClasses.tableCompact) }
        if striped { tableClassTokens.append(StructuralClasses.tableStriped) }
        if stickyHeader { tableClassTokens.append(StructuralClasses.tableStickyHead) }
        if overflow == .fit { tableClassTokens.append(StructuralClasses.tableFixed) }
        tableClassTokens.append(contentsOf: tableClasses)
        let resolvedClasses = tableClassTokens.map { session.emitCSSClassName(for: $0, mode: scope.mode) }
        let attrs: [(String, String?)] = [
            ("id", id),
            ("class", resolvedClasses.joined(separator: " "))
        ]
        session.html.openTag("table", attributes: attrs)
        session.html.openTag("thead")
        session.html.openTag("tr")
        if selectable {
            session.html.openTag("th")
            session.html.openTag(
                "input",
                attributes: [("type", "checkbox"), ("id", "\(id)-chk-all"), ("aria-label", "Select all")]
            )
            session.html.closeTag("th")
        }
        for col in columns {
            session.html.openTag("th", attributes: [("scope", "col"), ("data-es-tcol", "\(id):\(col.field)")])
            if col.sortable {
                session.html.openTag(
                    "button",
                    attributes: [("type", "button"), ("data-es-tsort", "\(id):\(col.field)")]
                )
                session.html.appendEscapedText(col.header)
                session.html.closeTag("button")
            } else {
                session.html.appendEscapedText(col.header)
            }
            session.html.closeTag("th")
        }
        session.html.closeTag("tr")
        session.html.closeTag("thead")
        session.html.openTag("tbody", attributes: [("id", tbodyID)])
        session.html.closeTag("tbody")
        session.html.closeTag("table")
    }

    func renderSwitchableTableShell(
        switchID: String,
        defaultMode: TableOverflowMode.SwitchableDefault,
        scrollCls: String,
        tbodyID: String,
        into session: inout RenderSession,
        scope: RenderScope
    ) {
        let groupName = "es-tbl-\(switchID)"
        let modes: [(String, TableOverflowMode.SwitchableDefault, String)] = [
            ("\(groupName)-scroll", .scroll, "Scroll"),
            ("\(groupName)-wide", .wide, "Wide"),
            ("\(groupName)-fit", .compact, "Fit")
        ]
        let shellCls = session.emitCSSClassName(for: StructuralClasses.tableShell, mode: scope.mode)
        let barCls = session.emitCSSClassName(for: StructuralClasses.tableBar, mode: scope.mode)
        let switchCls = session.emitCSSClassName(for: StructuralClasses.tableSwitch, mode: scope.mode)
        session.html.openTag("div", attributes: [("class", shellCls)])
        for (radioID, mode, _) in modes {
            var rAttrs: [(String, String?)] = [
                ("type", "radio"),
                ("id", radioID),
                ("name", groupName),
                ("data-es-table-mode", mode.rawValue)
            ]
            if mode == defaultMode { rAttrs.append(("checked", nil)) }
            session.html.openTag("input", attributes: rAttrs)
        }
        session.html.openTag("div", attributes: [("class", barCls)])
        session.html.openTag(
            "div",
            attributes: [("class", switchCls), ("role", "group"), ("aria-label", "Table layout")]
        )
        for (radioID, mode, title) in modes {
            session.html.openTag("label", attributes: [("for", radioID), ("data-es-table-opt", mode.rawValue)])
            session.html.appendEscapedText(title)
            session.html.closeTag("label")
        }
        session.html.closeTag("div")
        session.html.closeTag("div")
        openScrollRegion(classes: scrollCls, into: &session)
        emitRawTable(tbodyID: tbodyID, into: &session, scope: scope)
        session.html.closeTag("div")
        session.html.closeTag("div")
    }
}
