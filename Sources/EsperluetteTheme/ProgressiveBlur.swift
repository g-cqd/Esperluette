public import AemiCSS
public import EsperluetteHTML

/// Single-pass smoothstep-masked GPU progressive blur (`N = 1`, `blur = 2px`, clipped to `90%`
/// height, 9-stop smoothstep `mask-image`, 9-stop smoothstep tint with `alpha_max = 96%`, and
/// `contain: layout paint style`) for sticky mastheads, paired with a zero-readback smoothstep
/// alpha fade mask on horizontal scroll rails, S1 scroll-dissolving header hairline, and
/// `prefers-reduced-transparency` / `prefers-reduced-motion` fallbacks.
public enum ProgressiveBlur {
    public static let layerCount = 1
    public static let maxBlurPx = 2.0
    public static let blurStartFraction = 0.10
    public static let alphaMax = 0.96

    private enum Name: String {
        case mastheadStatic = "masthead-static"
        case mastheadInner = "masthead-inner"
        case mastheadBlur = "masthead-blur"
        case mastheadTint = "masthead-tint"
        case mastheadStroke = "masthead-stroke"
        case svgSprite = "svg-sprite"

        var css: CSSClass { CSSClass(rawValue) }
    }

    public static var mastheadStatic: CSSClass { Name.mastheadStatic.css }
    public static var mastheadInner: CSSClass { Name.mastheadInner.css }
    private static var mastheadBlur: CSSClass { Name.mastheadBlur.css }
    private static var mastheadTint: CSSClass { Name.mastheadTint.css }
    private static var mastheadStroke: CSSClass { Name.mastheadStroke.css }
    private static var svgSprite: CSSClass { Name.svgSprite.css }

    /// Smoothstep easing `3t² - 2t³` matching AemiFX's smooth Hermite ramp.
    static func smoothstep(_ t: Double) -> Double {
        let clamped = max(0, min(1, t))
        return clamped * clamped * (3 - 2 * clamped)
    }

    /// Emits the single smoothstep-masked blur layer + eased tint overlay for sticky mastheads.
    public static func headerBackdrop() -> HTMLFlow {
        div(classes: .class(mastheadBlur), .aria(.hidden, "true"), .data("markdown", "skip")) {
            span(.data("pb", "l1")) {}
            span(classes: .class(mastheadTint)) {}
        }
    }

    /// Emits the S1 measure-aligned hairline stroke under sticky mastheads that dissolves on scroll.
    public static func headerStroke() -> HTMLFlow {
        div(classes: .class(mastheadStroke), .aria(.hidden, "true"), .data("markdown", "skip")) {}
    }

    /// Scroll rails fade cleanly via `easedRailAlphaMask` with zero `backdrop-filter` GPU readbacks.
    public static func railEdges() -> HTMLFlow {
        HTMLFlow([])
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

    /// `AemiCSS` stylesheet for sticky 1-layer progressive-blur headers, S1 scroll-dissolving
    /// hairline, hidden SVG sprite, and reduced-transparency / reduced-motion accessibility.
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
                    justifyContent(.spaceBetween)
                    alignItems(.center)
                    minHeight(1.5.rem)
                    gap(ThemeVars.space4)
                }
                Rule(mastheadBlur) {
                    display(.none)
                    position(.absolute)
                    inset(.blockStart, 0.px)
                    inset(.inline, 0.px)
                    inset(.blockEnd, -28.px)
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
                Media(.print) {
                    Rule(mastheadBlur, mastheadStroke) { display(.none) }
                }
            }
        }
    }

    private static var layerRulesSheet: AemiCSS.StyleSheet {
        let blurHeight = (1.0 - blurStartFraction) * 100.0
        let blurValue = "blur(\(fmt(maxBlurPx, decimals: 2))px)"
        let hdrMask = easedLayerMask(direction: "to bottom", startPct: 22.0, endPct: 100.0)
        return StyleSheet {
            Layer(.components) {
                Rule(.class(mastheadBlur) > .attr("data-pb", equals: "l1")) {
                    position(.absolute)
                    inset(.blockStart, 0.px)
                    inset(.inline, 0.px)
                    height(blurHeight.pct)
                    custom("backdrop-filter", blurValue)
                    custom("-webkit-backdrop-filter", blurValue)
                    custom("mask-image", hdrMask)
                    custom("-webkit-mask-image", hdrMask)
                }
            }
        }
    }

    private static var accessibilitySheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Media(.raw("(prefers-reduced-transparency:reduce)")) {
                    Rule(.class(mastheadBlur) > .attr("data-pb")) { display(.none) }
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

    private static func easedLayerMask(direction: String, startPct: Double, endPct: Double) -> String {
        var stops: [String] = []
        for step in 0 ... 8 {
            let u = Double(step) / 8.0
            let pos = startPct + (endPct - startPct) * u
            let alpha = 1.0 - smoothstep(u)
            stops.append("rgb(0 0 0/\(fmt(alpha))) \(fmt(pos, decimals: 1))%")
        }
        return "linear-gradient(\(direction),\(stops.joined(separator: ",")))"
    }

    private static func easedTintGradient(direction: String) -> String {
        let shelfPct = 45.0
        var stops: [String] = [
            "color-mix(in oklab,var(--bg) \(fmt(alphaMax * 100.0, decimals: 1))%,transparent) 0%"
        ]
        for step in 0 ... 8 {
            let u = Double(step) / 8.0
            let pos = shelfPct + (100.0 - shelfPct) * u
            let pct = alphaMax * (1.0 - smoothstep(u)) * 100.0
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
