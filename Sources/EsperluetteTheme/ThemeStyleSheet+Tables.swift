public import AemiCSS

/// Built-in responsive Markdown table styles for `.md-table` containers and `.align-*` cells emitted
/// by `EsperluetteMarkdown`. Prevents wide tables from breaking out of prose columns or mobile viewports,
/// supports proper `thead`/`tbody` borders, and aligns numeric columns cleanly with `tabular-nums`.
public enum MarkdownTableStyleSheet {
    public static let tableWrap = CSSClass("md-table", preserveName: true)
    public static let alignLeft = CSSClass("align-left", preserveName: true)
    public static let alignCenter = CSSClass("align-center", preserveName: true)
    public static let alignRight = CSSClass("align-right", preserveName: true)

    public static var styleSheet: AemiCSS.StyleSheet {
        let rowHover: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 3.5, .transparent)
        return StyleSheet {
            Layer(.components) {
                Rule(tableWrap) {
                    maxWidth(100.pct)
                    overflowX(.auto)
                    margin(.block, 1.6.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    background(ThemeVars.surface)
                    custom("-webkit-overflow-scrolling", "touch")
                }
                Rule(.class(tableWrap) >> .element("table")) {
                    width(100.pct)
                    borderCollapse(.collapse)
                    margin(.zero)
                    fontSize(0.875.rem)
                    lineHeight(.unitless(1.5))
                }
                Rule(.class(tableWrap) >> .element("th"), .class(tableWrap) >> .element("td")) {
                    textAlign(.start)
                    padding(0.65.rem, 0.85.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    custom("vertical-align", "top")
                }
                Rule(.class(tableWrap) >> .element("th")) {
                    background(ThemeVars.surface2)
                    color(ThemeVars.fg)
                    fontWeight(.semibold)
                    fontSize(0.8125.rem)
                    whiteSpace(.nowrap)
                    custom("vertical-align", "bottom")
                }
                Rule((.class(tableWrap) >> .element("tbody")) >> .element("tr")) {
                    Hover { background(rowHover) }
                }
                Rule(
                    ((.class(tableWrap) >> .element("tbody"))
                        >> CSSSelector.compound([.element("tr"), .pseudoClass("last-child")]))
                        >> .element("td")
                ) {
                    border(.blockEnd, .zero, .none, .transparent)
                }
                Rule(.class(tableWrap) >> .class(alignLeft)) {
                    textAlign(.start)
                }
                Rule(.class(tableWrap) >> .class(alignCenter)) {
                    textAlign(.center)
                }
                Rule(.class(tableWrap) >> .class(alignRight)) {
                    textAlign(.end)
                    fontVariantNumeric(.tabularNums)
                }
                Rule(.class(tableWrap) >> .element("code")) {
                    whiteSpace(.nowrap)
                }
            }
        }
    }
}
