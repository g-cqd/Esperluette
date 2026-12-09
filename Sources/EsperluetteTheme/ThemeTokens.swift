public import EsperluetteCSS
public import EsperluettePublish

/// Default Esperluette design system tokens & base stylesheets (Swiss Ledger + Shelf).
///
/// Consuming sites can override any token cleanly in ``CSSLayer/overrides`` or supersede individual
/// components via ``ComponentStyle`` without forking `EsperluetteTheme`.
public enum ThemeTokens {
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
    public static let skip = StyleToken("skip")
    public static let masthead = StyleToken("masthead")
    public static let brand = StyleToken("brand")
    public static let ledger = StyleToken("ledger")
    public static let railMask = StyleToken("rail-mask")
    public static let rail = StyleToken("rail")
    public static let railStrip = StyleToken("rail-strip")
    public static let railTrack = StyleToken("rail-track")
    public static let button = StyleToken("button")
    public static let buttonPrimary = StyleToken("button-primary")

    /// Cosine-eased 9-stop horizontal edge mask for scrollable rails (zero Mach-band crease).
    public static let easedRailMask: String = {
        let alphas = "0,0.038,0.146,0.309,0.5,0.691,0.854,0.962".split(separator: ",")
        let steps = "0,0.125,0.25,0.375,0.5,0.625,0.75,0.875".split(separator: ",")
        let left = easeRamp(alphas: alphas, steps: steps, trailing: false)
        let right = easeRamp(alphas: alphas, steps: steps, trailing: true)
        let mid = ["rgb(0 0 0/1) var(--fade)", "rgb(0 0 0/1) calc(100% - var(--fade))"]
        return "linear-gradient(90deg," + (left + mid + right).joined(separator: ",") + ")"
    }()

    /// Base reset, tokens, layout, touch (44×44 px HIG), and A4 print stylesheet.
    public static var baseStyleSheet: StyleSheet {
        let fontSans =
            #"-apple-system,BlinkMacSystemFont,"SF Pro Text","SF Pro Web","Inter Web",system-ui,sans-serif"#
        let fontDisp =
            #"-apple-system,BlinkMacSystemFont,"SF Pro Display","SF Pro Web","Inter Display Web","Inter Web",sans-serif"#
        let rootCSS = [
            "color-scheme:light dark",
            "--font-sans:\(fontSans)",
            "--font-display:\(fontDisp)",
            #"--font-mono:ui-monospace,"SF Mono","Fragment Mono",Menlo,monospace"#,
            "--measure:44rem",
            "--gutter:max(1.25rem,env(safe-area-inset-left))",
            "--bg:light-dark(\(lightBackground),\(darkBackground))",
            "--fg:light-dark(\(lightForeground),\(darkForeground))",
            "--muted:light-dark(\(lightMuted),\(darkMuted))",
            "--rule:light-dark(#e6e5e1,#262624)",
            "--surface:light-dark(#ffffff,#1a1a19)",
            "--space-2:0.5rem", "--space-3:0.75rem", "--space-4:1rem",
            "--space-5:1.5rem", "--space-6:2.5rem", "--space-7:4rem"
        ]
        .joined(separator: ";")

        let bodyCSS =
            "background:var(--bg);color:var(--fg);font-family:var(--font-sans);font-size:0.9375rem;"
            + "line-height:1.5;font-size-adjust:from-font;font-optical-sizing:auto;"
            + "-webkit-font-smoothing:antialiased"

        var rules: [CSSRule] = [
            .selector(layer: .reset, selector: "*,*::before,*::after", declarations: parseCSS("box-sizing:border-box")),
            .selector(layer: .reset, selector: "html", declarations: parseCSS("overflow-x:clip")),
            .selector(
                layer: .reset,
                selector: "body,h1,h2,h3,h4,p,ul,ol,dl,dd,figure,blockquote",
                declarations: parseCSS("margin:0")
            ),
            .selector(layer: .tokens, selector: ":root", declarations: parseCSS(rootCSS)),
            .selector(layer: .base, selector: "body", declarations: parseCSS(bodyCSS))
        ]
        for spec in componentSpecs() {
            rules.append(
                .styled(
                    layer: spec.layer,
                    token: spec.token,
                    suffix: spec.suffix,
                    condition: spec.condition,
                    declarations: parseCSS(spec.css)
                )
            )
        }
        return StyleSheet(rules: rules)
    }

    private struct RuleSpec {
        let layer: CSSLayer
        let token: StyleToken
        let suffix: String
        let condition: CSSCondition?
        let css: String

        init(
            _ layer: CSSLayer,
            _ token: StyleToken,
            suffix: String = "",
            condition: CSSCondition? = nil,
            _ css: String
        ) {
            self.layer = layer
            self.token = token
            self.suffix = suffix
            self.condition = condition
            self.css = css
        }
    }

    private static func componentSpecs() -> [RuleSpec] {
        let pageCSS =
            "container:page / inline-size;width:min(100% - 2 * var(--gutter),var(--measure));"
            + "margin-inline:auto;padding-block:var(--space-7) 6rem"
        let skipCSS =
            "position:absolute;inset-inline-start:var(--gutter);inset-block-start:-3rem;z-index:10;"
            + "background:var(--fg);color:var(--bg);padding:0.4rem 0.75rem;border-radius:6px;"
            + "text-decoration:none;font-size:0.8125rem"
        let headCSS =
            "display:flex;align-items:baseline;justify-content:space-between;gap:var(--space-4);"
            + "border-block-end:1px solid var(--rule);padding-block-end:var(--space-3);margin-block-end:var(--space-5)"
        let railMaskCSS =
            "--inset:max(var(--gutter),calc(50vw - var(--measure) / 2));--fade:min(5rem,var(--inset));"
            + "margin-inline:calc(50% - 50vw);overflow:clip;mask-image:\(easedRailMask)"
        let railCSS =
            "scroll-padding-inline:var(--inset);padding-block:0.5rem 1rem;"
            + "overflow-x:auto;overflow-y:hidden;overscroll-behavior-x:none;"
            + "scroll-snap-type:x mandatory;scrollbar-width:none"
        let btnCSS =
            "display:inline-flex;align-items:center;padding:0.45rem 0.9rem;border-radius:999px;"
            + "border:1px solid var(--rule);font-weight:500;text-decoration:none"
        return [
            RuleSpec(.layout, page, pageCSS),
            RuleSpec(.components, skip, skipCSS),
            RuleSpec(.components, skip, suffix: ":focus", "inset-block-start:var(--space-3)"),
            RuleSpec(.print, skip, condition: .media("print"), "display:none"),
            RuleSpec(.components, masthead, headCSS),
            RuleSpec(.layout, ledger, "display:grid;grid-template-columns:7.5rem 1fr;column-gap:var(--space-5)"),
            RuleSpec(
                .layout,
                ledger,
                condition: .container("page (width < 34rem)"),
                "grid-template-columns:1fr;row-gap:var(--space-2)"
            ),
            RuleSpec(.components, railMask, railMaskCSS),
            RuleSpec(.components, rail, railCSS),
            RuleSpec(.components, railStrip, "display:flex;width:max-content;padding-inline:var(--inset)"),
            RuleSpec(.components, button, btnCSS),
            RuleSpec(
                .components,
                buttonPrimary,
                "background:var(--fg);color:var(--bg);border-color:var(--fg);font-weight:600"
            ),
            RuleSpec(.touch, button, condition: .media("(pointer: coarse), (max-width: 40rem)"), "min-block-size:44px")
        ]
    }

    private static func easeRamp(alphas: [Substring], steps: [Substring], trailing: Bool) -> [String] {
        let indices: [Int] = trailing ? Array((0 ..< alphas.count).reversed()) : Array(0 ..< alphas.count)
        return indices.map { idx in
            let edge = trailing ? "100%" : "0"
            let expr = trailing ? "calc(100% - var(--fade)*\(steps[idx]))" : "calc(var(--fade)*\(steps[idx]))"
            return "rgb(0 0 0/\(alphas[idx])) \(idx == 0 ? edge : expr)"
        }
    }

    private static func parseCSS(_ raw: String) -> [CSSDeclaration] {
        var out: [CSSDeclaration] = []
        for part in raw.split(separator: ";") {
            guard let colon = part.firstIndex(of: ":") else { continue }
            let prop = String(part[..<colon])
            let val = String(part[part.index(after: colon)...])
            out.append(CSSDeclaration(prop, val))
        }
        return out
    }
}
