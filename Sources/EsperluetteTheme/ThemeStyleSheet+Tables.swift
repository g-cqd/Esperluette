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
            anyTable >> .element("th"),
            anyTable >> .element("td")
        ])
        let anyHeadCell = anyTable >> .element("th")
        let anyFootCell = CSSSelector.list([
            (anyTable >> .element("tfoot")) >> .element("th"),
            (anyTable >> .element("tfoot")) >> .element("td")
        ])
        let lastBodyRowCells = CSSSelector.list([
            ((anyTable >> .element("tbody"))
                >> CSSSelector.compound([.element("tr"), .pseudoClass("last-child")]))
                >> .element("td"),
            ((anyTable >> .element("tbody"))
                >> CSSSelector.compound([.element("tr"), .pseudoClass("last-child")]))
                >> .element("th")
        ])
        let cellFirstChild = CSSSelector.list([
            (anyTable >> .element("td")) > CSSSelector.compound([.universal, .pseudoClass("first-child")]),
            (anyTable >> .element("th")) > CSSSelector.compound([.universal, .pseudoClass("first-child")])
        ])
        let cellLastChild = CSSSelector.list([
            (anyTable >> .element("td")) > CSSSelector.compound([.universal, .pseudoClass("last-child")]),
            (anyTable >> .element("th")) > CSSSelector.compound([.universal, .pseudoClass("last-child")])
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
                Rule(anyTable >> .element("caption")) {
                    custom("caption-side", "top")
                    textAlign(.start)
                    fontSize(0.8125.rem)
                    fontWeight(.semibold)
                    color(ThemeVars.muted)
                    padding(0.6.rem, 0.85.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    background(ThemeVars.surface2)
                }
                Rule(anyCell) {
                    textAlign(.start)
                    padding(0.55.rem, 0.85.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    custom("vertical-align", "top")
                }
                Rule(cellFirstChild) { margin(.blockStart, .zero) }
                Rule(cellLastChild) { margin(.blockEnd, .zero) }
                Rule(anyHeadCell) {
                    background(ThemeVars.surface2)
                    color(ThemeVars.fg)
                    fontWeight(.semibold)
                    fontSize(0.8125.rem)
                    custom("vertical-align", "bottom")
                }
                Rule(anyFootCell) {
                    background(ThemeVars.surface2)
                    color(ThemeVars.fg)
                    fontWeight(.semibold)
                    border(.blockStart, 1.px, .solid, .var(ThemeVars.faint))
                    border(.blockEnd, .zero, .none, .transparent)
                }
                Rule((anyTable >> .element("tbody")) >> .element("tr")) {
                    Hover { background(rowHover) }
                }
                Rule(lastBodyRowCells) {
                    border(.blockEnd, .zero, .none, .transparent)
                }
                Rule(anyTable >> .class(alignLeft)) { textAlign(.start) }
                Rule(anyTable >> .class(alignCenter)) { textAlign(.center) }
                Rule(anyTable >> .class(alignRight)) {
                    textAlign(.end)
                    fontVariantNumeric(.tabularNums)
                }
                Rule(anyTable >> .element("code")) {
                    whiteSpace(.normal)
                    overflowWrap(.anywhere)
                    custom("word-break", "normal")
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
                    overflowWrap(.anywhere)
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
