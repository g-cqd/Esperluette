public import AemiCSS
internal import EsperluetteHTML

/// Built-in responsive table, overflow, and structural HTML5 component styles for `EsperluetteTheme`,
/// `EsperluetteMarkdown` (`.md-table`), ``Table`` (`.es-table-scroll` / `.es-table`), and `Ampersand`
/// ``LiveTable``.
///
/// Key guarantees:
/// - Eliminates phantom top/bottom padding caused by `<p>` margins inside `<td>`/`<th>`.
/// - Keeps wide tables horizontally scrollable inside their container (`.es-table-scroll` / `.md-table`).
/// - Supports zero-JS `gcqd.fr`-style table layout switching (`.es-table-shell` -> `Scroll` / `Wide` / `Fit`).
/// - Lets inline `<code>` inside table cells wrap cleanly (`overflow-wrap: anywhere`) instead of blowing out columns.
public enum MarkdownTableStyleSheet {
    public static let tableWrap = CSSClass("md-table", preserveName: true)
    public static let alignLeft = StructuralClasses.alignLeading
    public static let alignCenter = StructuralClasses.alignCenter
    public static let alignRight = StructuralClasses.alignTrailing

    /// Expands a list of table-root selectors with a descendant combinator (never passes `.list(...)` on LHS of `>>`).
    static func underTableRoots(_ descendant: CSSSelector) -> CSSSelector {
        .list([
            .class(tableWrap) >> descendant,
            .class(StructuralClasses.tableScroll) >> descendant,
            .class(StructuralClasses.table) >> descendant
        ])
    }

    public static var styleSheet: AemiCSS.StyleSheet {
        tableCoreSheet + tableVariantsSheet + tableSwitcherSheet + overflowAndStructuralSheet
    }

    private static var tableCoreSheet: AemiCSS.StyleSheet {
        let rowHover: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 3.5, .transparent)
        let scrollWrap = CSSSelector.list([.class(tableWrap), .class(StructuralClasses.tableScroll)])
        let anyTable = CSSSelector.list([
            .class(tableWrap) >> .element("table"),
            .class(StructuralClasses.tableScroll) >> .element("table"),
            .class(StructuralClasses.table)
        ])
        let anyCell = CSSSelector.list([
            underTableRoots(.element("th")),
            underTableRoots(.element("td"))
        ])
        let anyHeadCell = underTableRoots(.element("th"))
        let anyFootCell = CSSSelector.list([
            underTableRoots(.element("tfoot") >> .element("th")),
            underTableRoots(.element("tfoot") >> .element("td"))
        ])
        let lastBodyRowCells = CSSSelector.list([
            underTableRoots(
                (.element("tbody") >> CSSSelector.compound([.element("tr"), .pseudoClass("last-child")]))
                    >> .element("td")
            ),
            underTableRoots(
                (.element("tbody") >> CSSSelector.compound([.element("tr"), .pseudoClass("last-child")]))
                    >> .element("th")
            )
        ])
        let cellFirstChild = CSSSelector.list([
            underTableRoots(.element("td") > CSSSelector.compound([.universal, .pseudoClass("first-child")])),
            underTableRoots(.element("th") > CSSSelector.compound([.universal, .pseudoClass("first-child")]))
        ])
        let cellLastChild = CSSSelector.list([
            underTableRoots(.element("td") > CSSSelector.compound([.universal, .pseudoClass("last-child")])),
            underTableRoots(.element("th") > CSSSelector.compound([.universal, .pseudoClass("last-child")]))
        ])

        return StyleSheet {
            Layer(.components) {
                Rule(scrollWrap) {
                    display(.block)
                    maxWidth(100.pct)
                    minWidth(.zero)
                    overflowX(.auto)
                    overscrollBehaviorX(.contain)
                    margin(.block, 1.25.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    background(ThemeVars.surface)
                    custom("-webkit-overflow-scrolling", "touch")
                    Supports(.supportsCornerShape(.squircle)) {
                        cornerShape(.squircle)
                        borderRadius(13.px)
                    }
                }
                Rule(anyTable) {
                    width(100.pct)
                    borderCollapse(.collapse)
                    margin(.zero)
                    fontSize(0.875.rem)
                    lineHeight(.unitless(1.48))
                }
                Rule(underTableRoots(.element("caption"))) {
                    custom("caption-side", "top")
                    textAlign(.start)
                    fontSize(0.8125.rem)
                    fontWeight(.semibold)
                    color(ThemeVars.muted)
                    padding(0.55.rem, 0.85.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    background(ThemeVars.surface2)
                }
                Rule(anyCell) {
                    textAlign(.start)
                    padding(0.55.rem, 0.85.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    custom("vertical-align", "top")
                }
                // Eliminate phantom top/bottom spacing from <p> or lists rendered inside cells.
                Rule(cellFirstChild) { margin(.blockStart, .zero) }
                Rule(cellLastChild) { margin(.blockEnd, .zero) }
                Rule(anyHeadCell) {
                    background(ThemeVars.surface2)
                    color(ThemeVars.fg)
                    fontWeight(.semibold)
                    fontSize(0.8125.rem)
                    whiteSpace(.nowrap)
                    custom("vertical-align", "bottom")
                }
                Rule(anyFootCell) {
                    background(ThemeVars.surface2)
                    color(ThemeVars.fg)
                    fontWeight(.semibold)
                    border(.blockStart, 1.px, .solid, .var(ThemeVars.faint))
                    border(.blockEnd, .zero, .none, .transparent)
                }
                Rule(underTableRoots(.element("tbody") >> .element("tr"))) {
                    Hover { background(rowHover) }
                }
                Rule(lastBodyRowCells) {
                    border(.blockEnd, .zero, .none, .transparent)
                }
                Rule(underTableRoots(.class(alignLeft))) { textAlign(.start) }
                Rule(underTableRoots(.class(alignCenter))) { textAlign(.center) }
                Rule(underTableRoots(.class(alignRight))) {
                    textAlign(.end)
                    fontVariantNumeric(.tabularNums)
                }
                // Keep code inside table cells clean (no nested pill border) and prevent 1-char column crushing;
                // `.es-table-scroll` / `.md-table` handles horizontal overflow gracefully when tables are wide.
                Rule(underTableRoots(.element("code"))) {
                    background(.transparent)
                    border(.zero, .none, .transparent)
                    padding(.zero)
                    fontSize(0.835.rem)
                    whiteSpace(.nowrap)
                    overflowWrap(.normal)
                }
            }
        }
    }

    private static var tableVariantsSheet: AemiCSS.StyleSheet {
        let zebraBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 2.5, .transparent)
        let compact = CSSSelector.class(StructuralClasses.tableCompact)
        let striped = CSSSelector.class(StructuralClasses.tableStriped)
        let stickyHead = CSSSelector.class(StructuralClasses.tableStickyHead)
        let stickyCol = CSSSelector.class(StructuralClasses.tableStickyCol)
        let fixed = CSSSelector.class(StructuralClasses.tableFixed)
        let bleed = CSSSelector.class(StructuralClasses.tableBleed)
        let wideHalf: CSSLength = .min(50.vw - ThemeVars.gutter, 36.rem)
        let wideWidth: CSSLength = .min(100.vw - 2 * ThemeVars.gutter, 72.rem)

        return StyleSheet {
            Layer(.components) {
                Rule(compact >> .element("th"), compact >> .element("td")) {
                    padding(0.4.rem, 0.65.rem)
                    fontSize(0.825.rem)
                }
                Rule(
                    (striped >> .element("tbody"))
                        >> CSSSelector.compound([.element("tr"), .pseudoClass("nth-child(even)")])
                ) {
                    background(zebraBg)
                }
                Rule((stickyHead >> .element("thead")) >> .element("th")) {
                    position(.sticky)
                    inset(.blockStart, .zero)
                    zIndex(2)
                }
                Rule(
                    (stickyCol >> .element("tr")) > CSSSelector.compound([.element("th"), .pseudoClass("first-child")]),
                    (stickyCol >> .element("tr")) > CSSSelector.compound([.element("td"), .pseudoClass("first-child")])
                ) {
                    position(.sticky)
                    inset(.inlineStart, .zero)
                    background(ThemeVars.surface)
                    zIndex(1)
                }
                Rule(
                    (stickyCol >> .element("thead"))
                        >> CSSSelector.compound([.element("th"), .pseudoClass("first-child")])
                ) {
                    background(ThemeVars.surface2)
                    zIndex(3)
                }
                Rule(fixed, fixed >> .element("table")) {
                    custom("table-layout", "fixed")
                    width(100.pct)
                }
                Rule(fixed >> .element("th"), fixed >> .element("td")) {
                    overflowWrap(.breakWord)
                }
                Rule(fixed >> .element("code")) {
                    whiteSpace(.normal)
                    overflowWrap(.breakWord)
                }
                Rule(bleed) {
                    width(wideWidth)
                    maxWidth(wideWidth)
                    margin(.inline, 50.pct - wideHalf)
                }
            }
        }
    }
}
