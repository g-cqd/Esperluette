internal import Esperluette

@StyleTokens("lede", "brand-mark", "nav-links", "footer-bar", "row-list", "row-item", "row-meta")
enum CardTokens {}

enum CardTheme {
    static var styleSheet: StyleSheet {
        ThemeStyleSheet.base
            + StyleSheet {
                Layer(.overrides) {
                    Rule(CardTokens.brandMark) {
                        display(.inlineFlex)
                        alignItems(.center)
                        gap(0.5.rem)
                        fontWeight(.semibold)
                        textDecoration(.none)
                    }
                    Rule(CardTokens.lede) {
                        fontSize(1.125.rem)
                        color(ThemeVars.muted)
                        maxWidth(52.ch)
                        margin(.blockEnd, ThemeVars.space6)
                    }
                    Rule(CardTokens.navLinks) {
                        display(.flex)
                        gap(ThemeVars.space4)
                        Descendant(.element("a")) {
                            textDecoration(.none)
                            color(ThemeVars.muted)
                            Hover { color(ThemeVars.fg) }
                        }
                        Descendant(.raw("a[aria-current=page]")) {
                            color(ThemeVars.fg)
                            fontWeight(.semibold)
                        }
                    }
                    Rule(CardTokens.rowList) {
                        display(.grid)
                        gap(ThemeVars.space2)
                        padding(.zero)
                        margin(.zero)
                    }
                    Rule(CardTokens.rowItem) {
                        display(.flex)
                        justifyContent(.spaceBetween)
                        alignItems(.baseline)
                        gap(ThemeVars.space4)
                        padding(.block, 0.45.rem)
                        border(.blockEnd, 1.px, .solid, ThemeVars.rule)
                    }
                    Rule(CardTokens.rowMeta) {
                        fontSize(0.875.rem)
                        color(ThemeVars.muted)
                        fontVariantNumeric(.tabularNums)
                    }
                    Rule(CardTokens.footerBar) {
                        margin(.blockStart, ThemeVars.space7)
                        padding(.blockStart, ThemeVars.space4)
                        border(.blockStart, 1.px, .solid, ThemeVars.rule)
                        display(.flex)
                        justifyContent(.spaceBetween)
                        fontSize(0.875.rem)
                        color(ThemeVars.muted)
                    }
                }
            }
    }
}
