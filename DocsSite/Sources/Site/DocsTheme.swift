internal import Esperluette

@CSSTokens(
    "docs-lede",
    "docs-list",
    "docs-row",
    "docs-meta",
    "docs-summary",
    "docs-crumbs",
    "docs-pager",
    "docs-footer",
    "docs-footer-links",
    "docs-footer-meta",
    "docs-prose"
)
enum DocsTheme {
    static var styleSheet: AemiCSS.StyleSheet {
        ThemeStyleSheet.base
            + StyleSheet {
                Layer(.components) {
                    Rule(docsLede) {
                        color(ThemeVars.muted)
                        fontSize(1.05.rem)
                        lineHeight(.unitless(1.6))
                        margin(.blockEnd, ThemeVars.space5)
                    }
                    Rule(docsList) {
                        display(.flex)
                        flexDirection(.column)
                        gap(ThemeVars.space3)
                    }
                    Rule(docsRow) {
                        display(.flex)
                        flexDirection(.column)
                        gap(0.25.rem)
                        padding(.blockEnd, ThemeVars.space3)
                        border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    }
                    Rule(docsMeta) {
                        color(ThemeVars.muted)
                        fontFamily(ThemeVars.fontMono)
                        fontSize(0.75.rem)
                    }
                    Rule(docsSummary) {
                        color(ThemeVars.muted)
                        fontSize(0.92.rem)
                    }
                    Rule(docsCrumbs) {
                        margin(.blockEnd, ThemeVars.space3)
                        color(ThemeVars.muted)
                        fontSize(0.8125.rem)
                        Descendant(.element("ol")) {
                            display(.flex)
                            flexWrap(.wrap)
                            gap(0.45.rem)
                        }
                    }
                    Rule(docsPager) {
                        display(.flex)
                        justifyContent(.spaceBetween)
                        gap(ThemeVars.space3)
                        margin(.blockStart, ThemeVars.space6)
                        padding(.blockStart, ThemeVars.space4)
                        border(.blockStart, 1.px, .solid, .var(ThemeVars.rule))
                        fontSize(0.9.rem)
                    }
                    Rule(docsFooter) {
                        margin(.blockStart, ThemeVars.space6)
                        padding(.blockStart, ThemeVars.space4)
                        border(.blockStart, 1.px, .solid, .var(ThemeVars.rule))
                        display(.flex)
                        flexDirection(.column)
                        gap(ThemeVars.space3)
                        fontSize(0.85.rem)
                        color(ThemeVars.muted)
                    }
                    Rule(docsFooterLinks, docsFooterMeta) {
                        display(.flex)
                        flexWrap(.wrap)
                        justifyContent(.spaceBetween)
                        alignItems(.center)
                        gap(ThemeVars.space3)
                    }
                    Rule(docsProse) {
                        display(.flex)
                        flexDirection(.column)
                        gap(ThemeVars.space3)
                        Descendant(.element("pre")) {
                            padding(0.85.rem, 1.0.rem)
                            border(1.px, .solid, .var(ThemeVars.rule))
                            borderRadius(10.px)
                            background(ThemeVars.surface)
                            overflowX(.auto)
                            fontFamily(ThemeVars.fontMono)
                            fontSize(0.8125.rem)
                        }
                    }
                }
            }
    }
}
