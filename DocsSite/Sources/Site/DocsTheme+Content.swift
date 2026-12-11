internal import Esperluette

extension DocsTheme {
    static var contentSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(docsHero) {
                    padding(.blockEnd, 2.5.rem)
                    margin(.blockEnd, 2.75.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    Descendant(.element("h1")) {
                        fontFamily(ThemeVars.fontDisplay)
                        fontSize(displayTitleSize)
                        fontWeight(.semibold)
                        letterSpacing(-0.028.em)
                        lineHeight(.unitless(1.08))
                        margin(.block, 0.65.rem, 1.0.rem)
                    }
                }
                Rule(docsEyebrow) {
                    display(.inlineBlock)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.75.rem)
                    fontWeight(.medium)
                    letterSpacing(0.06.em)
                    textTransform(.uppercase)
                    fontVariantNumeric(.tabularNums)
                    color(ThemeVars.muted)
                }
                Rule(docsHeroActions) {
                    display(.flex)
                    flexWrap(.wrap)
                    gap(0.75.rem)
                    margin(.block, 1.5.rem, 2.rem)
                }
                Rule(docsPageHead) {
                    padding(.blockEnd, 1.75.rem)
                    margin(.blockEnd, 2.25.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    Descendant(.element("h1")) {
                        fontFamily(ThemeVars.fontDisplay)
                        fontSize(displayTitleSize)
                        fontWeight(.semibold)
                        letterSpacing(-0.025.em)
                        lineHeight(.unitless(1.1))
                        margin(.block, 0.55.rem, 0.85.rem)
                    }
                }
                Rule(docsLede) {
                    color(ThemeVars.muted)
                    fontSize(1.0625.rem)
                    lineHeight(.unitless(1.6))
                    maxWidth(42.rem)
                }
                Rule(docsSection) {
                    margin(.blockStart, 3.25.rem)
                    Child(.element("h2")) {
                        fontFamily(ThemeVars.fontDisplay)
                        fontSize(1.35.rem)
                        fontWeight(.semibold)
                        letterSpacing(-0.02.em)
                        color(ThemeVars.fg)
                        margin(.blockEnd, 1.15.rem)
                    }
                }
                Rule(docsRailHead) {
                    display(.flex)
                    justifyContent(.spaceBetween)
                    alignItems(.baseline)
                    margin(.blockEnd, 0.65.rem)
                    Child(.element("h2")) {
                        fontFamily(ThemeVars.fontDisplay)
                        fontSize(1.35.rem)
                        fontWeight(.semibold)
                        letterSpacing(-0.02.em)
                        color(ThemeVars.fg)
                    }
                }
                Rule(docsRailCard) {
                    flex(1)
                    display(.flex)
                    flexDirection(.column)
                    gap(0.5.rem)
                    minHeight(10.5.rem)
                    padding(1.25.rem, 1.35.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(12.px)
                    background(ThemeVars.surface)
                    transition("border-color", 140.ms, .ease)
                    squircleRadius(16.px)
                    Hover { borderColor(ThemeVars.faint) }
                }
                Rule(docsGrid) {
                    display(.grid)
                    gridTemplateColumns(.repeat(.autoFit, .minmax(16.5.rem, 1.fr)))
                    gap(1.rem)
                }
                Rule(docsCard) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.45.rem)
                    padding(1.25.rem, 1.35.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(12.px)
                    background(ThemeVars.surface)
                    textDecoration(.none)
                    transition(
                        .item(property: "border-color", duration: 140.ms),
                        .item(property: "background-color", duration: 140.ms)
                    )
                    squircleRadius(16.px)
                    Hover { borderColor(ThemeVars.faint) }
                }
                Rule(docsCardEyebrow) {
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.7.rem)
                    fontWeight(.medium)
                    letterSpacing(0.07.em)
                    textTransform(.uppercase)
                    color(ThemeVars.muted)
                }
                Rule(docsCardTitle) {
                    fontFamily(ThemeVars.fontDisplay)
                    fontSize(1.0625.rem)
                    fontWeight(.semibold)
                    letterSpacing(-0.015.em)
                    color(ThemeVars.fg)
                    textDecoration(.none)
                }
                Rule(docsCardSummary) {
                    color(ThemeVars.muted)
                    fontSize(0.9.rem)
                    lineHeight(.unitless(1.58))
                }
                Rule(docsCardMeta) {
                    margin(.blockStart, .auto)
                    padding(.blockStart, 0.55.rem)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.74.rem)
                    fontVariantNumeric(.tabularNums)
                    color(ThemeVars.muted)
                }
                Rule(docsCrumbs) {
                    margin(.blockEnd, 1.15.rem)
                    color(ThemeVars.muted)
                    fontSize(0.8125.rem)
                    Descendant(.element("ol")) {
                        display(.flex)
                        flexWrap(.wrap)
                        alignItems(.center)
                        gap(0.45.rem)
                    }
                    Descendant(.element("li") + .element("li")) {
                        Before {
                            content(.string("/"))
                            color(ThemeVars.faint)
                            margin(.inlineEnd, 0.45.rem)
                        }
                    }
                }
                Rule(docsPager) {
                    display(.grid)
                    gridTemplateColumns(.repeat(.count(2), .minmax(.zero, 1.fr)))
                    gap(1.rem)
                    margin(.blockStart, 3.25.rem)
                    padding(.blockStart, 2.rem)
                    border(.blockStart, 1.px, .solid, .var(ThemeVars.rule))
                    Media(.maxWidth(36.rem)) {
                        gridTemplateColumns(.length(1.fr))
                    }
                    Media(.print) { display(.none) }
                }
                Rule(docsPagerCard) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.25.rem)
                    padding(1.0.rem, 1.2.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(12.px)
                    background(ThemeVars.surface)
                    textDecoration(.none)
                    transition("border-color", 140.ms, .ease)
                    squircleRadius(16.px)
                    Hover { borderColor(ThemeVars.faint) }
                }
                Rule(docsPagerNext) {
                    textAlign(.end)
                }
                Rule(docsPagerLabel) {
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.72.rem)
                    letterSpacing(0.05.em)
                    textTransform(.uppercase)
                    color(ThemeVars.muted)
                }
                Rule(docsPagerTitle) {
                    fontWeight(.semibold)
                    fontSize(0.95.rem)
                    color(ThemeVars.fg)
                }
                Rule(docsFooter) {
                    margin(.blockStart, 4.rem)
                    padding(.blockStart, 1.75.rem)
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
            }
        }
    }
}
