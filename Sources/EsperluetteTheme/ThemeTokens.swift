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
    public static let easedRailMask: String = {
        let stops: [(String, String)] = [
            ("0", "0"), ("0.038", "0.125"), ("0.146", "0.25"), ("0.309", "0.375"),
            ("0.5", "0.5"), ("0.691", "0.625"), ("0.854", "0.75"), ("0.962", "0.875")
        ]
        let left = stops.map { alpha, pos in
            pos == "0" ? "rgb(0 0 0 / \(alpha)) 0" : "rgb(0 0 0 / \(alpha)) calc(var(--fade) * \(pos))"
        }
        let right = stops.reversed()
            .map { alpha, pos in
                pos == "0" ? "rgb(0 0 0 / \(alpha)) 100%" : "rgb(0 0 0 / \(alpha)) calc(100% - var(--fade) * \(pos))"
            }
        let middle = ["rgb(0 0 0 / 1) var(--fade)", "rgb(0 0 0 / 1) calc(100% - var(--fade))"]
        return "linear-gradient(90deg," + (left + middle + right).joined(separator: ",") + ")"
    }()

    /// Base reset, tokens, layout, touch (44×44 px HIG), and A4 print stylesheet.
    public static var baseStyleSheet: StyleSheet {
        StyleSheet(rules: [
            selectorRule(.reset, "*,*::before,*::after", [("box-sizing", "border-box")]),
            selectorRule(.reset, "body,h1,h2,h3,h4,p,ul,ol,dl,dd,figure,blockquote", [("margin", "0")]),
            selectorRule(.tokens, ":root", rootTokenPairs),
            selectorRule(.base, "body", bodyPairs),
            styledRule(
                .layout,
                page,
                [
                    ("container", "page / inline-size"), ("width", "min(100% - 2 * var(--gutter),var(--measure))"),
                    ("margin-inline", "auto"), ("padding-block", "var(--space-7) 6rem")
                ]
            ),
            styledRule(
                .components,
                masthead,
                [
                    ("display", "flex"), ("align-items", "baseline"), ("justify-content", "space-between"),
                    ("gap", "var(--space-4)"), ("border-block-end", "1px solid var(--rule)"),
                    ("padding-block-end", "var(--space-3)"), ("margin-block-end", "var(--space-5)")
                ]
            ),
            styledRule(
                .layout,
                ledger,
                [
                    ("display", "grid"), ("grid-template-columns", "7.5rem 1fr"), ("column-gap", "var(--space-5)")
                ]
            ),
            styledRule(
                .layout,
                ledger,
                condition: .container("page (width < 34rem)"),
                [
                    ("grid-template-columns", "1fr"), ("row-gap", "var(--space-2)")
                ]
            ),
            styledRule(
                .components,
                rail,
                [
                    ("--inset", "max(var(--gutter),calc(50vw - var(--measure) / 2))"),
                    ("--fade", "min(5rem,var(--inset))"), ("margin-inline", "calc(50% - 50vw)"),
                    ("overflow-x", "auto"), ("scroll-snap-type", "x mandatory"),
                    ("scrollbar-width", "none"), ("mask-image", easedRailMask)
                ]
            ),
            styledRule(
                .components,
                railStrip,
                [
                    ("display", "flex"), ("width", "max-content"), ("padding-inline", "var(--inset)")
                ]
            ),
            styledRule(
                .components,
                button,
                [
                    ("display", "inline-flex"), ("align-items", "center"), ("padding", "0.45rem 0.9rem"),
                    ("border-radius", "999px"), ("border", "1px solid var(--rule)"),
                    ("font-weight", "500"), ("text-decoration", "none")
                ]
            ),
            styledRule(
                .components,
                buttonPrimary,
                [
                    ("background", "var(--fg)"), ("color", "var(--bg)"),
                    ("border-color", "var(--fg)"), ("font-weight", "600")
                ]
            ),
            styledRule(
                .touch,
                button,
                condition: .media("(pointer: coarse), (max-width: 40rem)"),
                [
                    ("min-block-size", "44px")
                ]
            )
        ])
    }

    private static let rootTokenPairs: [(String, String)] = [
        ("color-scheme", "light dark"),
        (
            "--font-sans",
            #"-apple-system,BlinkMacSystemFont,"SF Pro Text","SF Pro Web","Inter Web",system-ui,"Helvetica Neue",sans-serif"#
        ),
        (
            "--font-display",
            #"-apple-system,BlinkMacSystemFont,"SF Pro Display","SF Pro Web","Inter Display Web","Inter Web",system-ui,sans-serif"#
        ),
        ("--font-mono", #"ui-monospace,"SF Mono","Fragment Mono",Menlo,monospace"#),
        ("--measure", "44rem"), ("--gutter", "max(1.25rem,env(safe-area-inset-left))"),
        ("--bg", "light-dark(\(lightBackground),\(darkBackground))"),
        ("--fg", "light-dark(\(lightForeground),\(darkForeground))"),
        ("--muted", "light-dark(\(lightMuted),\(darkMuted))"),
        ("--rule", "light-dark(#e6e5e1,#262624)"), ("--surface", "light-dark(#ffffff,#1a1a19)"),
        ("--space-2", "0.5rem"), ("--space-3", "0.75rem"), ("--space-4", "1rem"),
        ("--space-5", "1.5rem"), ("--space-6", "2.5rem"), ("--space-7", "4rem")
    ]

    private static let bodyPairs: [(String, String)] = [
        ("background", "var(--bg)"), ("color", "var(--fg)"), ("font-family", "var(--font-sans)"),
        ("font-size", "0.9375rem"), ("line-height", "1.5"), ("font-size-adjust", "from-font"),
        ("font-optical-sizing", "auto"), ("-webkit-font-smoothing", "antialiased")
    ]

    private static func selectorRule(_ layer: CSSLayer, _ selector: String, _ pairs: [(String, String)]) -> CSSRule {
        .selector(layer: layer, selector: selector, declarations: pairs.map { CSSDeclaration($0.0, $0.1) })
    }

    private static func styledRule(
        _ layer: CSSLayer,
        _ token: StyleToken,
        condition: CSSCondition? = nil,
        _ pairs: [(String, String)]
    ) -> CSSRule {
        .styled(
            layer: layer,
            token: token,
            condition: condition,
            declarations: pairs.map { CSSDeclaration($0.0, $0.1) }
        )
    }
}
