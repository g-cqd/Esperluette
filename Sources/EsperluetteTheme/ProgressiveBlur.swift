public import AemiCSS
public import EsperluetteHTML

/// Single-pass steep-smoothstep (`smoothstep(u^3)`) GPU progressive blur for sticky mastheads
/// (`N = 1`, `blur = 2.5px`, `overhang = 22px`, `blurHold = 25%`, `blurEnd = 100%`, `bpow = 3.0`,
/// `tintAlpha = 96%`, `tintShelf = 0%`, `tpow = 3.0`, `contain: layout paint style`), paired with
/// 1-layer clipped edge blur (`1.5px`) + smoothstep alpha fade mask on horizontal scroll rails,
/// S1 scroll-dissolving header hairline, and `prefers-reduced-transparency` / `prefers-reduced-motion` fallbacks.
public enum ProgressiveBlur {
    public static let layerCount = 1
    public static let maxBlurPx = 2.5
    public static let railBlurPx = 1.5
    public static let overhangPx = 22.0
    public static let blurHoldPercent = 25.0
    public static let steepness = 3.0
    public static let alphaMax = 0.96

    private enum Name: String {
        case mastheadStatic = "masthead-static"
        case mastheadInner = "masthead-inner"
        case mastheadBlur = "masthead-blur"
        case mastheadTint = "masthead-tint"
        case mastheadStroke = "masthead-stroke"
        case railBlurLeft = "rail-blur-l"
        case railBlurRight = "rail-blur-r"
        case svgSprite = "svg-sprite"

        var css: CSSClass { CSSClass(rawValue) }
    }

    public static var mastheadStatic: CSSClass { Name.mastheadStatic.css }
    public static var mastheadInner: CSSClass { Name.mastheadInner.css }
    private static var mastheadBlur: CSSClass { Name.mastheadBlur.css }
    private static var mastheadTint: CSSClass { Name.mastheadTint.css }
    private static var mastheadStroke: CSSClass { Name.mastheadStroke.css }
    private static var railBlurLeft: CSSClass { Name.railBlurLeft.css }
    private static var railBlurRight: CSSClass { Name.railBlurRight.css }
    private static var svgSprite: CSSClass { Name.svgSprite.css }

    /// Smoothstep easing `3t² - 2t³`, optionally shaped by `power` (`smoothstep(u^power)`).
    static func smoothstep(_ t: Double, power: Double = 1.0) -> Double {
        let clamped = max(0, min(1, t))
        let shaped = power == 1.0 ? clamped : pow(clamped, power)
        return shaped * shaped * (3 - 2 * shaped)
    }

    private static func pow(_ base: Double, _ exp: Double) -> Double {
        if exp == 3.0 { return base * base * base }
        if exp == 2.0 { return base * base }
        var result = 1.0
        for _ in 0 ..< Int(exp.rounded()) { result *= base }
        return result
    }

    private static func decorativeDiv(_ cssClass: CSSClass, @HTMLFlowBuilder content: () -> [HTMLTreeEntry]) -> HTMLFlow
    {
        div(classes: .class(cssClass), .aria(.hidden, "true"), .data("markdown", "skip"), content: content)
    }

    /// Emits the single smoothstep-masked blur layer + steep-smoothstep tint overlay for sticky mastheads.
    public static func headerBackdrop() -> HTMLFlow {
        decorativeDiv(mastheadBlur) {
            span(.data("pb", "l1")) {}
            span(classes: .class(mastheadTint)) {}
        }
    }

    /// Emits the S1 measure-aligned hairline stroke under sticky mastheads that dissolves on scroll.
    public static func headerStroke() -> HTMLFlow {
        decorativeDiv(mastheadStroke) {}
    }

    /// Emits 1-layer clipped edge blur overlays (`1.5px`) on left & right rail edges alongside `easedRailAlphaMask`.
    public static func railEdges() -> HTMLFlow {
        HTMLFlow {
            for edge in [railBlurLeft, railBlurRight] {
                decorativeDiv(edge) { span(.data("pb", "r1")) {} }
            }
        }
    }

    /// 9-stop smoothstep alpha fade mask for `.rail` (`alpha_max = 96%`, `starts = 0%`).
    public static var easedRailAlphaMask: CSSVisualValue.MaskImage {
        var stops: [CSSVisualValue.GradientStop] = []
        for step in 0 ... 8 {
            let u = Double(step) / 8.0
            let alpha = 1.0 - alphaMax * (1.0 - smoothstep(u))
            let pos: CSSLength = step == 0 ? .zero : .calc(.var(ThemeVars.fade) * u)
            stops.append(.stop(.literal("rgb(0 0 0/\(fmt(alpha)))"), pos))
        }
        stops.append(.stop(.literal("rgb(0 0 0/1)"), .var(ThemeVars.fade)))
        stops.append(.stop(.literal("rgb(0 0 0/1)"), .calc(.percent(100) - .var(ThemeVars.fade))))
        for step in (0 ... 8).reversed() {
            let u = Double(step) / 8.0
            let alpha = 1.0 - alphaMax * (1.0 - smoothstep(u))
            let pos: CSSLength = step == 0 ? .percent(100) : .calc(.percent(100) - .var(ThemeVars.fade) * u)
            stops.append(.stop(.literal("rgb(0 0 0/\(fmt(alpha)))"), pos))
        }
        return .linearGradient(.toRight, stops)
    }

    /// `AemiCSS` stylesheet for sticky 1-layer steep-smoothstep header blur, 1-layer rail edge blur,
    /// S1 scroll-dissolving hairline, hidden SVG sprite, and reduced-transparency / reduced-motion fallbacks.
    public static var styleSheet: AemiCSS.StyleSheet {
        baseRulesSheet + layerRulesSheet + accessibilitySheet
    }

    private static var stickyMastheadRules: CSSRuleItem {
        let insetEdge: CSSLength = .max(.var(ThemeVars.gutter), 50.vw - ThemeVars.measure / 2)
        return CSSRuleItem.position(.sticky)
            .inset(.blockStart, 0.px)
            .zIndex(40)
            .margin(.inline, 50.pct - 50.vw)
            .padding(.inline, insetEdge)
            .border(.blockEnd, 0.px, .solid, .transparent)
    }

    private static var baseRulesSheet: AemiCSS.StyleSheet {
        let insetEdge: CSSLength = .max(.var(ThemeVars.gutter), 50.vw - ThemeVars.measure / 2)
        let stickySel = CSSSelector.compound([.class(ThemeClasses.masthead), .not(.class(mastheadStatic))])
        return StyleSheet {
            Keyframes("es-stroke-out") {
                From { opacity(1) }
                To { opacity(0) }
            }
            Layer(.components) {
                Rule(svgSprite) {
                    position(.absolute)
                    width(0.px)
                    height(0.px)
                    overflow(.hidden)
                    pointerEvents(.none)
                }
                Rule(mastheadInner) {
                    position(.relative)
                    zIndex(1)
                    display(.flex)
                    flexWrap(.wrap)
                    justifyContent(.spaceBetween)
                    alignItems(.center)
                    minHeight(1.5.rem)
                    gap(0.65.rem, .var(ThemeVars.space4))
                }
                Rule(mastheadBlur) {
                    display(.none)
                    position(.absolute)
                    inset(.blockStart, 0.px)
                    inset(.inline, 0.px)
                    inset(.blockEnd, (-overhangPx).px)
                    pointerEvents(.none)
                    zIndex(0)
                    custom("contain", "layout paint style")
                }
                Rule(mastheadTint) {
                    position(.absolute)
                    inset(0.px)
                    custom("background", easedTintGradient(direction: "to bottom"))
                }
                Rule(mastheadStroke) {
                    display(.none)
                    position(.absolute)
                    inset(.blockEnd, 0.px)
                    inset(.inline, insetEdge)
                    height(1.px)
                    background(ThemeVars.rule)
                    pointerEvents(.none)
                    zIndex(3)
                }
                Supports(.supports(property: "animation-timeline", value: "scroll()")) {
                    Rule(stickySel) { stickyMastheadRules }
                    Rule(mastheadBlur) { display(.block) }
                    Rule(mastheadStroke) {
                        display(.block)
                        animation("es-stroke-out linear both")
                        animationTimeline("scroll(root)")
                        animationRange("0px 44px")
                    }
                }
                Rule(railBlurLeft, railBlurRight) {
                    position(.absolute)
                    inset(.block, 0.px)
                    width(ThemeVars.fade)
                    pointerEvents(.none)
                    zIndex(4)
                    custom("contain", "layout paint style")
                }
                Rule(railBlurLeft) { inset(.inlineStart, 0.px) }
                Rule(railBlurRight) {
                    inset(.inlineEnd, 0.px)
                    transform(.scaleX(-1))
                }
                Media(.print) {
                    Rule(mastheadBlur, mastheadStroke, railBlurLeft, railBlurRight) { display(.none) }
                }
            }
        }
    }

    private static func maskedBlurLayer(blur: String, mask: String) -> CSSRuleItem {
        CSSRuleItem.position(.absolute)
            .inset(0.px)
            .custom("backdrop-filter", blur)
            .custom("-webkit-backdrop-filter", blur)
            .custom("mask-image", mask)
            .custom("-webkit-mask-image", mask)
    }

    private static var layerRulesSheet: AemiCSS.StyleSheet {
        let hdrBlur = "blur(\(fmt(maxBlurPx, decimals: 2))px)"
        let hdrMask = easedLayerMask(
            direction: "to bottom",
            startPct: blurHoldPercent,
            endPct: 100.0,
            power: steepness
        )
        let railBlur = "blur(\(fmt(railBlurPx, decimals: 2))px)"
        let railMask = easedLayerMask(direction: "to right", startPct: 15.0, endPct: 100.0, power: 1.0)
        return StyleSheet {
            Layer(.components) {
                Rule(.class(mastheadBlur) > .attr("data-pb", equals: "l1")) {
                    maskedBlurLayer(blur: hdrBlur, mask: hdrMask)
                }
                Rule(
                    .class(railBlurLeft) > .attr("data-pb", equals: "r1"),
                    .class(railBlurRight) > .attr("data-pb", equals: "r1")
                ) {
                    maskedBlurLayer(blur: railBlur, mask: railMask)
                }
            }
        }
    }

    private static var accessibilitySheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Media(.raw("(prefers-reduced-transparency:reduce),(forced-colors:active)")) {
                    Rule(.class(mastheadBlur) > .attr("data-pb")) { display(.none) }
                    Rule(railBlurLeft, railBlurRight) { display(.none) }
                    Rule(mastheadBlur) { inset(0.px) }
                    Rule(mastheadTint) { background(ThemeVars.bg) }
                    Rule(mastheadStroke) {
                        opacity(1)
                        animation("none")
                    }
                    Rule(ThemeClasses.rail) {
                        custom("mask-image", "none")
                        custom("-webkit-mask-image", "none")
                    }
                }
                Media(.raw("(prefers-reduced-motion:reduce)")) {
                    Rule(mastheadStroke) {
                        opacity(1)
                        animation("none")
                    }
                }
            }
        }
    }

    private static func easedLayerMask(
        direction: String,
        startPct: Double,
        endPct: Double,
        power: Double
    ) -> String {
        var stops: [String] = []
        if startPct > 0.1 { stops.append("rgb(0 0 0/1) 0%") }
        for step in 0 ... 10 {
            let u = Double(step) / 10.0
            let pos = startPct + (endPct - startPct) * u
            let alpha = 1.0 - smoothstep(u, power: power)
            stops.append("rgb(0 0 0/\(fmt(alpha))) \(fmt(pos, decimals: 1))%")
        }
        return "linear-gradient(\(direction),\(stops.joined(separator: ",")))"
    }

    private static func easedTintGradient(direction: String) -> String {
        var stops: [String] = []
        for step in 0 ... 10 {
            let u = Double(step) / 10.0
            let pos = 100.0 * u
            let pct = alphaMax * (1.0 - smoothstep(u, power: steepness)) * 100.0
            stops.append(
                "color-mix(in oklab,var(--bg) \(fmt(pct, decimals: 1))%,transparent) \(fmt(pos, decimals: 1))%"
            )
        }
        return "linear-gradient(\(direction),\(stops.joined(separator: ",")))"
    }

    private static func fmt(_ value: Double, decimals: Int = 3) -> String {
        let scale = decimals == 1 ? 10.0 : (decimals == 2 ? 100.0 : 1000.0)
        var text = String((value * scale).rounded() / scale)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text == "-0" ? "0" : text
    }
}
