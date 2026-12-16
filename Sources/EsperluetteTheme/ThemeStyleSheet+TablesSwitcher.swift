internal import AemiCSS
internal import EsperluetteHTML

extension MarkdownTableStyleSheet {
    static var tableSwitcherSheet: AemiCSS.StyleSheet {
        let shell = CSSSelector.class(StructuralClasses.tableShell)
        let bar = CSSSelector.class(StructuralClasses.tableBar)
        let sw = CSSSelector.class(StructuralClasses.tableSwitch)
        let scrollBox = CSSSelector.class(StructuralClasses.tableScroll)

        let scrollChecked = CSSSelector.compound([
            .element("input"),
            .attr("data-es-table-mode", equals: "scroll"),
            .pseudoClass("checked")
        ])
        let wideChecked = CSSSelector.compound([
            .element("input"),
            .attr("data-es-table-mode", equals: "wide"),
            .pseudoClass("checked")
        ])
        let fitChecked = CSSSelector.compound([
            .element("input"),
            .attr("data-es-table-mode", equals: "compact"),
            .pseudoClass("checked")
        ])

        let activeLabels = CSSSelector.list([
            ((shell > scrollChecked) ~ bar) >> .attr("data-es-table-opt", equals: "scroll"),
            ((shell > wideChecked) ~ bar) >> .attr("data-es-table-opt", equals: "wide"),
            ((shell > fitChecked) ~ bar) >> .attr("data-es-table-opt", equals: "compact")
        ])
        let hoverBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 6, .transparent)
        let activeBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 9, .transparent)
        let wideHalf: CSSLength = .min(50.vw - ThemeVars.gutter, 36.rem)
        let wideWidth: CSSLength = .min(100.vw - 2 * ThemeVars.gutter, 72.rem)

        return StyleSheet {
            Layer(.components) {
                Rule(shell) {
                    minWidth(.zero)
                    maxWidth(100.pct)
                    margin(.block, 1.25.rem)
                }
                Rule(shell >> scrollBox) {
                    margin(.block, .zero)
                }
                Rule(shell > .element("input")) {
                    position(.absolute)
                    width(1.px)
                    height(1.px)
                    overflow(.hidden)
                    clipPath(.inset(50.pct))
                    whiteSpace(.nowrap)
                }
                Rule(bar) {
                    display(.flex)
                    justifyContent(.end)
                    alignItems(.center)
                    margin(.blockEnd, 0.45.rem)
                    Media(.print) { display(.none) }
                }
                Rule(sw) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(2.px)
                    padding(2.px)
                    borderRadius(9.px)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    background(ThemeVars.surface2)
                    Descendant(.element("label")) {
                        fontFamily(ThemeVars.fontMono)
                        fontSize(0.72.rem)
                        fontWeight(.medium)
                        padding(0.2.rem, 0.55.rem)
                        borderRadius(7.px)
                        cursor(.pointer)
                        color(ThemeVars.muted)
                        transition(
                            .item(property: "color", duration: 140.ms),
                            .item(property: "background-color", duration: 140.ms)
                        )
                        Hover {
                            color(ThemeVars.fg)
                            background(hoverBg)
                        }
                    }
                }
                Rule(activeLabels) {
                    color(ThemeVars.fg)
                    background(activeBg)
                }
                Rule((shell > wideChecked) ~ scrollBox) {
                    width(wideWidth)
                    maxWidth(wideWidth)
                    margin(.inline, 50.pct - wideHalf)
                }
                Rule(((shell > fitChecked) ~ scrollBox) >> .element("table")) {
                    custom("table-layout", "fixed")
                    width(100.pct)
                }
                Rule(
                    ((shell > fitChecked) ~ scrollBox) >> .element("th"),
                    ((shell > fitChecked) ~ scrollBox) >> .element("td")
                ) {
                    padding(0.4.rem, 0.6.rem)
                    fontSize(0.8125.rem)
                    overflowWrap(.breakWord)
                }
                Rule(((shell > fitChecked) ~ scrollBox) >> .element("code")) {
                    whiteSpace(.normal)
                    overflowWrap(.breakWord)
                }
            }
        }
    }

    static var overflowAndStructuralSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(StructuralClasses.contain) {
                    minWidth(.zero)
                    maxWidth(100.pct)
                }
                Rule(StructuralClasses.scrollX) {
                    display(.block)
                    minWidth(.zero)
                    maxWidth(100.pct)
                    overflowX(.auto)
                    overscrollBehaviorX(.contain)
                    custom("-webkit-overflow-scrolling", "touch")
                }
                Rule(StructuralClasses.scrollY) {
                    display(.block)
                    minWidth(.zero)
                    maxWidth(100.pct)
                    overflowY(.auto)
                    custom("-webkit-overflow-scrolling", "touch")
                }
                Rule(StructuralClasses.scrollBoth) {
                    display(.block)
                    minWidth(.zero)
                    maxWidth(100.pct)
                    overflow(.auto)
                    custom("-webkit-overflow-scrolling", "touch")
                }
                Rule(StructuralClasses.wrapAnywhere) {
                    whiteSpace(.normal)
                    overflowWrap(.anywhere)
                }
                Rule(StructuralClasses.nowrap) {
                    whiteSpace(.nowrap)
                }
                Rule(StructuralClasses.truncate) {
                    overflow(.hidden)
                    textOverflow(.ellipsis)
                    whiteSpace(.nowrap)
                }
                Rule(StructuralClasses.disclosure) {
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    background(ThemeVars.surface)
                    padding(0.65.rem, 0.95.rem)
                    margin(.block, 0.75.rem)
                    Descendant(.element("summary")) {
                        cursor(.pointer)
                        fontWeight(.medium)
                        color(ThemeVars.fg)
                    }
                }
                Rule(StructuralClasses.groupBox) {
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    background(ThemeVars.surface)
                    padding(0.9.rem, 1.1.rem)
                    margin(.block, 1.rem)
                    Descendant(.element("legend")) {
                        fontSize(0.8125.rem)
                        fontWeight(.semibold)
                        color(ThemeVars.muted)
                        padding(.zero, 0.4.rem)
                    }
                }
                Rule(StructuralClasses.labeledList) {
                    margin(.block, 1.rem)
                    Descendant(.element("dt")) {
                        fontSize(0.8125.rem)
                        fontWeight(.semibold)
                        color(ThemeVars.muted)
                    }
                    Descendant(.element("dd")) {
                        margin(.zero)
                        color(ThemeVars.fg)
                        minWidth(.zero)
                        overflowWrap(.anywhere)
                    }
                }
                Rule(StructuralClasses.labeledListHorizontal) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.55.rem)
                    Descendant(StructuralClasses.labeledListEntry) {
                        display(.grid)
                        gridTemplateColumns(.length(11.rem), .minmax(.zero, 1.fr))
                        gap(0.35.rem, 1.rem)
                        alignItems(.baseline)
                        padding(.blockEnd, 0.55.rem)
                        border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                        Media(.maxWidth(36.rem)) {
                            gridTemplateColumns(.minmax(.zero, 1.fr))
                        }
                    }
                }
                Rule(StructuralClasses.figure) {
                    margin(.block, 1.25.rem)
                    Descendant(.element("figcaption")) {
                        fontSize(0.8125.rem)
                        color(ThemeVars.muted)
                        margin(.blockStart, 0.5.rem)
                    }
                }
                Rule(StructuralClasses.headingGroup) {
                    margin(.blockEnd, 1.rem)
                    Descendant(.element("p")) {
                        color(ThemeVars.muted)
                        fontSize(0.92.rem)
                    }
                }
            }
        }
    }
}
