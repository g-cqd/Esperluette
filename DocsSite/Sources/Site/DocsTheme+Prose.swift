internal import Esperluette

extension DocsTheme {
    static var proseSheet: AemiCSS.StyleSheet {
        let bodyInk: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 90, .var(ThemeVars.bg))
        return StyleSheet {
            Layer(.components) {
                Rule(docsProse) {
                    fontSize(0.96875.rem)
                    lineHeight(.unitless(1.72))
                    color(bodyInk)
                    Descendant(.element("p")) {
                        margin(.blockEnd, 1.15.rem)
                    }
                    Descendant(.element("h2")) {
                        fontFamily(ThemeVars.fontDisplay)
                        fontSize(1.4.rem)
                        fontWeight(.semibold)
                        letterSpacing(-0.022.em)
                        lineHeight(.unitless(1.25))
                        color(ThemeVars.fg)
                        margin(.block, 2.75.rem, 0.85.rem)
                        padding(.blockStart, 1.4.rem)
                        border(.blockStart, 1.px, .solid, .var(ThemeVars.rule))
                        Qualifier(.pseudoClass("first-child")) {
                            margin(.blockStart, .zero)
                            padding(.blockStart, .zero)
                            border(.blockStart, .zero, .none, .transparent)
                        }
                    }
                    Descendant(.element("h3")) {
                        fontFamily(ThemeVars.fontDisplay)
                        fontSize(1.1.rem)
                        fontWeight(.semibold)
                        letterSpacing(-0.015.em)
                        lineHeight(.unitless(1.3))
                        color(ThemeVars.fg)
                        margin(.block, 2.0.rem, 0.6.rem)
                    }
                    Descendant(.element("li") + .element("li")) {
                        margin(.blockStart, 0.5.rem)
                    }
                    Descendant(.element("strong")) {
                        color(ThemeVars.fg)
                        fontWeight(.semibold)
                    }
                    Descendant(.element("blockquote")) {
                        position(.relative)
                        margin(.block, 1.5.rem)
                        padding(.block, 0.95.rem)
                        padding(.inlineEnd, 1.25.rem)
                        padding(.inlineStart, 1.6.rem)
                        border(1.px, .solid, .var(ThemeVars.rule))
                        borderRadius(12.px)
                        squircleRadius(16.px)
                        background(ThemeVars.surface)
                        color(ThemeVars.muted)
                        Before {
                            content(.string(""))
                            position(.absolute)
                            inset(.block, 0.7.rem)
                            inset(.inlineStart, 0.65.rem)
                            width(3.px)
                            borderRadius(999.px)
                            background(ThemeVars.fg)
                        }
                        Descendant(.element("p")) {
                            margin(.blockEnd, .zero)
                        }
                    }
                    Descendant(.element("table")) {
                        width(100.pct)
                        borderCollapse(.collapse)
                        margin(.block, 1.6.rem)
                        fontSize(0.875.rem)
                        lineHeight(.unitless(1.55))
                    }
                    Descendant(.element("hr")) {
                        border(.zero, .none, .transparent)
                        border(.blockStart, 1.px, .solid, .var(ThemeVars.rule))
                        margin(.block, 2.25.rem)
                    }
                }
                Rule(.class(docsProse) >> .element("ul"), .class(docsProse) >> .element("ol")) {
                    padding(.inlineStart, 1.45.rem)
                    margin(.blockEnd, 1.25.rem)
                }
                Rule(.class(docsProse) >> .element("th"), .class(docsProse) >> .element("td")) {
                    textAlign(.start)
                    padding(0.65.rem, 0.85.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                }
                Rule(.class(docsProse) >> .element("th")) {
                    background(ThemeVars.surface2)
                    color(ThemeVars.fg)
                    fontWeight(.semibold)
                    fontSize(0.8125.rem)
                }
            }
        }
    }

    static var hoverAndTouchSheet: AemiCSS.StyleSheet {
        let touchQuery: CSSMediaQuery = .pointerCoarse || .maxWidth(40.rem)
        return ThemeStyleSheet.prosePillRules(for: [.class(docsProse) >> .element("a")])
            + ThemeStyleSheet.squirclePillRules(for: [.class(docsCrumbs) >> .element("a")])
            + StyleSheet {
                Layer(.touch) {
                    Media(touchQuery) {
                        Rule(docsSideLink, docsPagerCard) {
                            minSize(.block, 44.px)
                        }
                        Rule(.class(docsTocList) >> .element("a")) {
                            minSize(.block, 40.px)
                            display(.flex)
                            alignItems(.center)
                        }
                    }
                }
            }
    }
}
