public import AemiCSS

/// Built-in Apple/Xcode-inspired light/dark syntax highlighting, inline code, and code-block
/// stylesheet for `EsperluetteMarkdown` (`CodeHighlighter`). Every foreground color passes
/// WCAG 2.1 AA contrast on both light (`#ffffff`) and dark (`#1a1a19`) surfaces, and
/// `AemiCSSOptimizer` automatically prunes unused token rules on sites without code blocks.
public enum CodeHighlightStyleSheet {
    private static let tokenPalette: [(token: String, light: String, dark: String)] = [
        ("tok-type", "#0f68a0", "#5dd8ff"),
        ("tok-fn", "#2c666d", "#72c7b4"),
        ("tok-prop", "#2e5082", "#a5bef0"),
        ("tok-string", "#c41a16", "#fc6a5d"),
        ("tok-num", "#1c00cf", "#d9c878"),
        ("tok-attr", "#7a4018", "#fd9c4f")
    ]

    public static var styleSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.base) {
                Rule(.element("code"), .element("kbd"), .element("samp")) {
                    fontFamily(ThemeVars.fontMono)
                }
            }
            Layer(.components) {
                Rule(.not(.element("pre")) > .element("code")) {
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.855.em)
                    fontWeight(.medium)
                    background(ThemeVars.surface2)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(5.px)
                    padding(0.12.em, 0.36.em)
                    color(ThemeVars.fg)
                    overflowWrap(.breakWord)
                }
                Rule(.class(.preserved("code-block"))) {
                    background(ThemeVars.surface)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    overflow(.clip)
                    margin(.block, 1.5.rem)
                    Supports(.supportsCornerShape(.squircle)) {
                        cornerShape(.squircle)
                        borderRadius(14.px)
                    }
                    Descendant(.element("pre")) {
                        margin(.zero)
                        padding(1.05.rem, 1.2.rem)
                        background(.transparent)
                        border(.zero, .none, .transparent)
                        borderRadius(.zero)
                        overflowX(.auto)
                        fontFamily(ThemeVars.fontMono)
                        fontSize(0.8125.rem)
                        lineHeight(.unitless(1.65))
                        tabSize(4)
                    }
                    Descendant(.element("code")) {
                        background(.transparent)
                        border(.zero, .none, .transparent)
                        padding(.zero)
                        fontSize(1.em)
                        fontWeight(.regular)
                        overflowWrap(.normal)
                    }
                }
                Rule(.class(.preserved("code-lang"))) {
                    display(.block)
                    padding(0.42.rem, 1.2.rem)
                    background(ThemeVars.surface2)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.7.rem)
                    fontWeight(.medium)
                    letterSpacing(0.06.em)
                    textTransform(.uppercase)
                    color(ThemeVars.muted)
                }
                Rule(.class(.preserved("tok-kw"))) {
                    color(.lightDark(.validatedHex("#9b2393"), .validatedHex("#fc5fa3")))
                    fontWeight(.medium)
                }
                for (token, light, dark) in tokenPalette {
                    Rule(.class(.preserved(token))) {
                        color(.lightDark(.validatedHex(light), .validatedHex(dark)))
                    }
                }
                Rule(.class(.preserved("tok-comment"))) {
                    color(ThemeVars.muted)
                    fontStyle(.italic)
                }
            }
        }
    }
}
