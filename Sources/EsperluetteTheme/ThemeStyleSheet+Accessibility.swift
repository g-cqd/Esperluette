internal import AemiCSS
public import EsperluettePublish

extension ThemeStyleSheet {
    /// Light and dark palette foreground/background contrast pairs verified against WCAG 2.1.
    public static let contrastPairs: [ContrastPair] = [
        ContrastPair(name: "light.fg-on-bg", foregroundHex: "#141413", backgroundHex: "#fbfbf9", minimumWCAGRatio: 4.5),
        ContrastPair(
            name: "light.muted-on-bg",
            foregroundHex: "#5c5b57",
            backgroundHex: "#fbfbf9",
            minimumWCAGRatio: 4.5
        ),
        ContrastPair(
            name: "dark.fg-on-bg",
            foregroundHex: "#ededeb",
            backgroundHex: "#111110",
            minimumWCAGRatio: 4.5
        ),
        ContrastPair(
            name: "dark.muted-on-bg",
            foregroundHex: "#9b9a95",
            backgroundHex: "#111110",
            minimumWCAGRatio: 4.5
        )
    ]

    private static let highContrastTable: [(CSSVariable<CSSColor>, String)] = [
        (ThemeVars.bg, "#ffffff|#000000|Canvas"),
        (ThemeVars.surface, "#ffffff|#121211|Canvas"),
        (ThemeVars.surface2, "#ecebe6|#1f1f1d|Canvas"),
        (ThemeVars.fg, "#000000|#ffffff|CanvasText"),
        (ThemeVars.muted, "#363532|#d2d0ca|CanvasText"),
        (ThemeVars.faint, "#595854|#a1a09b|CanvasText"),
        (ThemeVars.rule, "#767570|#787772|ButtonBorder")
    ]

    private struct ContrastEntry {
        let token: CSSVariable<CSSColor>
        let light: String
        let dark: String
        let system: String
    }

    /// High-contrast (`prefers-contrast: more`) and Windows High Contrast (`forced-colors: active`)
    /// token and focus-ring rules. Leaves default Light & Dark rendering 0px / 0-color unchanged.
    static var contrastAccessibilitySheet: AemiCSS.StyleSheet {
        let moreContrast = CSSMediaQuery.raw("(prefers-contrast:more)")
        let forcedColors = CSSMediaQuery.raw("(forced-colors:active)")
        let proseLink = CSSSelector.element("p") >> .element("a")
        let entries = highContrastTable.map { token, spec -> ContrastEntry in
            let parts = spec.split(separator: "|").map(String.init)
            return ContrastEntry(token: token, light: parts[0], dark: parts[1], system: parts[2])
        }
        return StyleSheet {
            Layer(.tokens) {
                Media(moreContrast) {
                    Rule(.root) {
                        for entry in entries {
                            set(entry.token, .lightDark(.validatedHex(entry.light), .validatedHex(entry.dark)))
                        }
                    }
                }
                Media(forcedColors) {
                    Rule(.root) {
                        for entry in entries {
                            custom(entry.token.name.rawValue, entry.system)
                        }
                        custom("--hc-accent", "Highlight")
                        custom("--hc-accent-fg", "HighlightText")
                    }
                }
            }
            Layer(.base) {
                Media(moreContrast) {
                    Rule(.pseudoClass("focus-visible")) { custom("outline-width", "2.5px") }
                    Rule(proseLink) {
                        custom("text-decoration-color", "currentColor")
                        custom("text-decoration-thickness", "1.5px")
                    }
                }
                Media(forcedColors) {
                    Rule(.pseudoClass("focus-visible")) { custom("outline", "2.5px solid var(--hc-accent)") }
                    Rule(proseLink) { custom("text-decoration-color", "currentColor") }
                }
            }
            Layer(.components) {
                Media(forcedColors) {
                    Rule(ThemeClasses.buttonPrimary) {
                        custom("background", "var(--hc-accent)")
                        custom("color", "var(--hc-accent-fg)")
                        borderColor(ThemeVars.rule)
                    }
                }
            }
        }
    }
}
