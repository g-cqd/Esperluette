public import EsperluetteCSS
public import EsperluettePublish

/// Default Esperluette design system tokens & base stylesheets (Swiss Ledger + Shelf).
///
/// Consuming sites can override any token cleanly in ``CSSLayer/overrides`` or supersede individual
/// components via ``ComponentStyle`` without forking `EsperluetteTheme`.
public enum ThemeTokens {
    // Verified light & dark warm-neutral palette (checked against WCAG 2.1 AA via AemiColor).
    public static let lightBackground = "#fbfbf9"
    public static let lightForeground = "#141413"
    public static let lightMuted = "#5c5b57"
    public static let darkBackground = "#121211"
    public static let darkForeground = "#ecebe8"
    public static let darkMuted = "#a1a09b"

    /// Contrast pairs enforced by ``SiteAuditor/auditContrast(_:)`` in CI.
    public static let contrastPairs: [ContrastPair] = [
        ContrastPair(
            name: "light.fg/bg",
            foregroundHex: lightForeground,
            backgroundHex: lightBackground,
            minimumWCAGRatio: 7.0
        ),
        ContrastPair(
            name: "light.muted/bg",
            foregroundHex: lightMuted,
            backgroundHex: lightBackground,
            minimumWCAGRatio: 4.5
        ),
        ContrastPair(
            name: "dark.fg/bg",
            foregroundHex: darkForeground,
            backgroundHex: darkBackground,
            minimumWCAGRatio: 7.0
        ),
        ContrastPair(
            name: "dark.muted/bg",
            foregroundHex: darkMuted,
            backgroundHex: darkBackground,
            minimumWCAGRatio: 4.5
        )
    ]

    public static let page = StyleToken("page")
    public static let masthead = StyleToken("masthead")
    public static let brand = StyleToken("brand")
    public static let ledger = StyleToken("ledger")
    public static let rows = StyleToken("rows")
    public static let row = StyleToken("row")
    public static let rowDesc = StyleToken("desc")
    public static let rowMeta = StyleToken("meta")
    public static let railWrap = StyleToken("rail-wrap")
    public static let rail = StyleToken("rail")
    public static let railStrip = StyleToken("rail-strip")
    public static let railTrack = StyleToken("rail-track")
    public static let button = StyleToken("button")
    public static let buttonPrimary = StyleToken("button-primary")
    public static let footer = StyleToken("site-footer")

    /// Cosine-eased 9-stop horizontal edge mask for scrollable rails (zero Mach-band crease).
    public static let easedRailMask = """
        linear-gradient(90deg,\
        rgb(0 0 0 / 0) 0,\
        rgb(0 0 0 / 0.038) calc(var(--fade) * 0.125),\
        rgb(0 0 0 / 0.146) calc(var(--fade) * 0.25),\
        rgb(0 0 0 / 0.309) calc(var(--fade) * 0.375),\
        rgb(0 0 0 / 0.5) calc(var(--fade) * 0.5),\
        rgb(0 0 0 / 0.691) calc(var(--fade) * 0.625),\
        rgb(0 0 0 / 0.854) calc(var(--fade) * 0.75),\
        rgb(0 0 0 / 0.962) calc(var(--fade) * 0.875),\
        rgb(0 0 0 / 1) var(--fade),\
        rgb(0 0 0 / 1) calc(100% - var(--fade)),\
        rgb(0 0 0 / 0.962) calc(100% - var(--fade) * 0.875),\
        rgb(0 0 0 / 0.854) calc(100% - var(--fade) * 0.75),\
        rgb(0 0 0 / 0.691) calc(100% - var(--fade) * 0.625),\
        rgb(0 0 0 / 0.5) calc(100% - var(--fade) * 0.5),\
        rgb(0 0 0 / 0.309) calc(100% - var(--fade) * 0.375),\
        rgb(0 0 0 / 0.146) calc(100% - var(--fade) * 0.25),\
        rgb(0 0 0 / 0.038) calc(100% - var(--fade) * 0.125),\
        rgb(0 0 0 / 0) 100%)
        """

    /// Base reset, tokens, layout, touch (44×44 px HIG), and A4 print stylesheet.
    public static var baseStyleSheet: StyleSheet {
        StyleSheet {
            CSSRule.selector(
                layer: .reset,
                selector: "*,*::before,*::after",
                declarations: [CSSDeclaration("box-sizing", "border-box")]
            )
            CSSRule.selector(
                layer: .reset,
                selector: "body,h1,h2,h3,h4,p,ul,ol,dl,dd,figure,blockquote",
                declarations: [CSSDeclaration("margin", "0")]
            )
            CSSRule.selector(
                layer: .tokens,
                selector: ":root",
                declarations: [
                    CSSDeclaration("color-scheme", "light dark"),
                    CSSDeclaration(
                        "--font-sans",
                        #"-apple-system,BlinkMacSystemFont,"SF Pro Text","SF Pro Web","Inter Web",system-ui,"Helvetica Neue",sans-serif"#
                    ),
                    CSSDeclaration(
                        "--font-display",
                        #"-apple-system,BlinkMacSystemFont,"SF Pro Display","SF Pro Web","Inter Display Web","Inter Web",system-ui,sans-serif"#
                    ),
                    CSSDeclaration("--font-mono", #"ui-monospace,"SF Mono","Fragment Mono",Menlo,monospace"#),
                    CSSDeclaration("--measure", "44rem"),
                    CSSDeclaration("--gutter", "max(1.25rem,env(safe-area-inset-left))"),
                    CSSDeclaration("--bg", "light-dark(\(lightBackground),\(darkBackground))"),
                    CSSDeclaration("--fg", "light-dark(\(lightForeground),\(darkForeground))"),
                    CSSDeclaration("--muted", "light-dark(\(lightMuted),\(darkMuted))"),
                    CSSDeclaration("--rule", "light-dark(#e6e5e1,#262624)"),
                    CSSDeclaration("--surface", "light-dark(#ffffff,#1a1a19)"),
                    CSSDeclaration("--space-2", "0.5rem"),
                    CSSDeclaration("--space-3", "0.75rem"),
                    CSSDeclaration("--space-4", "1rem"),
                    CSSDeclaration("--space-5", "1.5rem"),
                    CSSDeclaration("--space-6", "2.5rem"),
                    CSSDeclaration("--space-7", "4rem")
                ]
            )
            CSSRule.selector(
                layer: .base,
                selector: "body",
                declarations: [
                    CSSDeclaration("background", "var(--bg)"),
                    CSSDeclaration("color", "var(--fg)"),
                    CSSDeclaration("font-family", "var(--font-sans)"),
                    CSSDeclaration("font-size", "0.9375rem"),
                    CSSDeclaration("line-height", "1.5"),
                    CSSDeclaration("font-size-adjust", "from-font"),
                    CSSDeclaration("font-optical-sizing", "auto"),
                    CSSDeclaration("-webkit-font-smoothing", "antialiased")
                ]
            )
            CSSRule.styled(
                layer: .layout,
                token: page,
                declarations: [
                    CSSDeclaration("container", "page / inline-size"),
                    CSSDeclaration("width", "min(100% - 2 * var(--gutter),var(--measure))"),
                    CSSDeclaration("margin-inline", "auto"),
                    CSSDeclaration("padding-block", "var(--space-7) 6rem")
                ]
            )
            CSSRule.styled(
                layer: .components,
                token: masthead,
                declarations: [
                    CSSDeclaration("display", "flex"),
                    CSSDeclaration("align-items", "baseline"),
                    CSSDeclaration("justify-content", "space-between"),
                    CSSDeclaration("gap", "var(--space-4)"),
                    CSSDeclaration("border-block-end", "1px solid var(--rule)"),
                    CSSDeclaration("padding-block-end", "var(--space-3)"),
                    CSSDeclaration("margin-block-end", "var(--space-5)")
                ]
            )
            CSSRule.styled(
                layer: .layout,
                token: ledger,
                declarations: [
                    CSSDeclaration("display", "grid"),
                    CSSDeclaration("grid-template-columns", "7.5rem 1fr"),
                    CSSDeclaration("column-gap", "var(--space-5)")
                ]
            )
            CSSRule.styled(
                layer: .layout,
                token: ledger,
                condition: .container("page (width < 34rem)"),
                declarations: [
                    CSSDeclaration("grid-template-columns", "1fr"),
                    CSSDeclaration("row-gap", "var(--space-2)")
                ]
            )
            CSSRule.styled(
                layer: .components,
                token: rail,
                declarations: [
                    CSSDeclaration("--inset", "max(var(--gutter),calc(50vw - var(--measure) / 2))"),
                    CSSDeclaration("--fade", "min(5rem,var(--inset))"),
                    CSSDeclaration("margin-inline", "calc(50% - 50vw)"),
                    CSSDeclaration("overflow-x", "auto"),
                    CSSDeclaration("scroll-snap-type", "x mandatory"),
                    CSSDeclaration("scrollbar-width", "none"),
                    CSSDeclaration("mask-image", easedRailMask)
                ]
            )
            CSSRule.styled(
                layer: .components,
                token: railStrip,
                declarations: [
                    CSSDeclaration("display", "flex"),
                    CSSDeclaration("width", "max-content"),
                    CSSDeclaration("padding-inline", "var(--inset)")
                ]
            )
            CSSRule.styled(
                layer: .components,
                token: button,
                declarations: [
                    CSSDeclaration("display", "inline-flex"),
                    CSSDeclaration("align-items", "center"),
                    CSSDeclaration("padding", "0.45rem 0.9rem"),
                    CSSDeclaration("border-radius", "999px"),
                    CSSDeclaration("border", "1px solid var(--rule)"),
                    CSSDeclaration("font-weight", "500"),
                    CSSDeclaration("text-decoration", "none")
                ]
            )
            CSSRule.styled(
                layer: .components,
                token: buttonPrimary,
                declarations: [
                    CSSDeclaration("background", "var(--fg)"),
                    CSSDeclaration("color", "var(--bg)"),
                    CSSDeclaration("border-color", "var(--fg)"),
                    CSSDeclaration("font-weight", "600")
                ]
            )
            CSSRule.styled(
                layer: .touch,
                token: button,
                condition: .media("(pointer: coarse), (max-width: 40rem)"),
                declarations: [CSSDeclaration("min-block-size", "44px")]
            )
        }
    }
}
