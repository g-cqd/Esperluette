internal import Esperluette

@StyleTokens("post-list", "post-item", "post-meta", "tag-row", "tag-pill", "prose", "site-footer")
enum BlogTokens {}

enum BlogTheme {
    static var styleSheet: StyleSheet {
        ThemeStyleSheet.base
            + StyleSheet {
                Layer(.overrides) {
                    Rule(BlogTokens.postList) {
                        display(.grid)
                        gap(ThemeVars.space4)
                        padding(.zero)
                        margin(.zero)
                    }
                    Rule(BlogTokens.postItem) {
                        padding(.blockEnd, ThemeVars.space4)
                        border(.blockEnd, 1.px, .solid, ThemeVars.rule)
                        Descendant(.element("h2")) {
                            margin(.blockStart, .zero)
                            margin(.blockEnd, 0.25.rem)
                            fontSize(1.25.rem)
                        }
                    }
                    Rule(BlogTokens.postMeta) {
                        fontSize(0.875.rem)
                        color(ThemeVars.muted)
                        margin(.blockStart, .zero)
                        margin(.blockEnd, 0.4.rem)
                    }
                    Rule(BlogTokens.tagRow) {
                        display(.flex)
                        flexWrap(.wrap)
                        gap(0.4.rem)
                        margin(.blockStart, ThemeVars.space2)
                    }
                    Rule(BlogTokens.tagPill) {
                        display(.inlineBlock)
                        fontSize(0.75.rem)
                        padding(0.15.rem, 0.55.rem)
                        border(1.px, .solid, ThemeVars.rule)
                        borderRadius(999.px)
                        textDecoration(.none)
                        color(ThemeVars.muted)
                        Hover { color(ThemeVars.fg) }
                    }
                    Rule(BlogTokens.prose) {
                        margin(.blockStart, ThemeVars.space5)
                        Descendant(.element("pre")) {
                            padding(ThemeVars.space4)
                            borderRadius(10.px)
                            border(1.px, .solid, ThemeVars.rule)
                            overflow(.auto)
                        }
                        Descendant(.element("table")) {
                            width(100.pct)
                            custom("border-collapse", "collapse")
                            margin(.block, ThemeVars.space4)
                        }
                        Descendant(.list([.element("th"), .element("td")])) {
                            padding(0.5.rem, 0.75.rem)
                            border(.blockEnd, 1.px, .solid, ThemeVars.rule)
                            textAlign(.left)
                        }
                    }
                    Rule(BlogTokens.siteFooter) {
                        margin(.blockStart, ThemeVars.space7)
                        padding(.blockStart, ThemeVars.space4)
                        border(.blockStart, 1.px, .solid, ThemeVars.rule)
                        display(.flex)
                        gap(ThemeVars.space4)
                        fontSize(0.875.rem)
                        color(ThemeVars.muted)
                    }
                }
            }
    }
}
