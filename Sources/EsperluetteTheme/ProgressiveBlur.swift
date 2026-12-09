public import AemiCSS
public import EsperluetteHTML

/// Smoothstep-eased 9-layer GPU progressive blur + eased alpha mask (`curve = 3t² - 2t³`,
/// `N = 9`, `blur = 0px → 2px`, `blur_span = 90%` starting at `10%`, `alpha_max = 96%`
/// starting at `0%`) shared by sticky headers and horizontal scroll rails, plus S1 scroll-dissolving
/// header hairline and `prefers-reduced-transparency` / `prefers-reduced-motion` fallbacks.
public enum ProgressiveBlur {
    public static let layerCount = 9
    public static let maxBlurPx = 2.0
    public static let blurStartFraction = 0.10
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

    /// Smoothstep easing `3t² - 2t³` matching AemiFX's smooth Hermite ramp.
    static func smoothstep(_ t: Double) -> Double {
        let clamped = max(0, min(1, t))
        return clamped * clamped * (3 - 2 * clamped)
    }

    private static func blurContainer(_ cls: CSSClass, includeTint: Bool) -> HTMLFlow {
        HTMLFlow.div(classes: .class(cls), .aria(.hidden, "true"), .data("markdown", "skip")) {
            for idx in 1 ... layerCount {
                HTMLFlow.span(.data("pb", "l\(idx)")) {}
            }
            if includeTint {
                HTMLFlow.span(classes: .class(mastheadTint)) {}
            }
        }
    }

    /// Emits the 9 progressive-blur layers + eased tint overlay for sticky mastheads.
    public static func headerBackdrop() -> HTMLFlow {
        blurContainer(mastheadBlur, includeTint: true)
    }

    /// Emits the S1 measure-aligned hairline stroke under sticky mastheads that dissolves on scroll.
    public static func headerStroke() -> HTMLFlow {
        HTMLFlow.div(classes: .class(mastheadStroke), .aria(.hidden, "true"), .data("markdown", "skip")) {}
    }

    /// Emits left and right progressive-blur overlays for horizontal scroll rails.
    public static func railEdges() -> HTMLFlow {
        HTMLFlow(
            blurContainer(railBlurLeft, includeTint: false).entries
                + blurContainer(railBlurRight, includeTint: false).entries
        )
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

    /// `AemiCSS` stylesheet for sticky progressive-blur headers, S1 scroll-dissolving hairline,
    /// rail edge overlays, hidden SVG sprite, and reduced-transparency / reduced-motion accessibility.
    public static var styleSheet: AemiCSS.StyleSheet {
        baseRulesSheet + layerRulesSheet + accessibilitySheet
    }

    private static var stickyMastheadRules: CSSRuleItem {
        let insetEdge: CSSLength = .max(.var(ThemeVars.gutter), .calc(.vw(50) - .var(ThemeVars.measure) / 2))
        return CSSRuleItem.position(.sticky)
            .inset(.blockStart, .px(0))
            .zIndex(40)
            .margin(.inline, .calc(.percent(50) - .vw(50)))
            .padding(.inline, insetEdge)
            .custom("border-block-end", "none")
            .media(.print) {
                .position(.static)
                    .margin(.inline, .zero)
                    .padding(.inline, .zero)
                    .border(.blockEnd, .px(1), .solid, .var(ThemeVars.rule))
            }
    }

    private static var baseRulesSheet: AemiCSS.StyleSheet {
        let insetEdge: CSSLength = .max(.var(ThemeVars.gutter), .calc(.vw(50) - .var(ThemeVars.measure) / 2))
        let stickySel = CSSSelector.compound([.class(ThemeClasses.masthead), .not(.class(mastheadStatic))])
        let jsScrolledStroke = CSSSelector.attr("data-scrolled", equals: "on") >> .class(mastheadStroke)
        let strokeKeyframes = CSSKeyframes(
            name: "es-stroke-out",
            stops: [
                .init("from", declarations: [CSSDeclaration(property: "opacity", value: "1")]),
                .init("to", declarations: [CSSDeclaration(property: "opacity", value: "0")])
            ]
        )
        let jsOn = CSSSelector.attr("data-sticky", equals: "on")
        return StyleSheet {
            CSSNode([.keyframes(strokeKeyframes)])
            CSSNode.layer(.components) {
                .rule(.class(svgSprite)) {
                    .position(.absolute).width(.px(0)).height(.px(0)).overflow(.hidden).pointerEvents(.none)
                }
                .rule(.class(mastheadInner)) {
                    .position(.relative).zIndex(1).display(.flex).justifyContent(.spaceBetween)
                        .alignItems(.baseline).gap(.var(ThemeVars.space4))
                }
                .rule(.class(mastheadBlur)) {
                    .display(.none).position(.absolute).inset(.blockStart, .px(0)).inset(.inline, .px(0))
                        .inset(.blockEnd, .px(-28)).pointerEvents(.none).zIndex(0)
                        .media(.print) { .display(.none) }
                }
                .rule(.class(mastheadBlur) > .element("span")) { .position(.absolute).inset(.px(0)) }
                .rule(.class(mastheadTint)) { .custom("background", easedTintGradient(direction: "to bottom")) }
                .rule(.class(mastheadStroke)) {
                    .display(.none).position(.absolute).inset(.blockEnd, .px(0)).inset(.inline, insetEdge)
                        .height(.px(1)).background(.var(ThemeVars.rule)).pointerEvents(.none).zIndex(3)
                        .transition("opacity", .ms(180), .ease)
                        .media(.print) { .display(.none) }
                }
                .supports(.supports(property: "animation-timeline", value: "scroll()")) {
                    .rule(stickySel) { stickyMastheadRules }
                        .rule(.class(mastheadBlur)) { .display(.block) }
                        .rule(.class(mastheadStroke)) {
                            .display(.block)
                                .custom("animation", "es-stroke-out linear both")
                                .custom("animation-timeline", "scroll(root)")
                                .custom("animation-range", "0px 44px")
                        }
                }
                .rule(jsOn >> stickySel, preserved: true) { stickyMastheadRules }
                .rule(.list([jsOn >> .class(mastheadBlur), jsOn >> .class(mastheadStroke)]), preserved: true) {
                    .display(.block)
                }
                .rule(jsScrolledStroke, preserved: true) { .opacity(0) }
                .rule(.class(railBlurLeft), .class(railBlurRight)) {
                    .position(.absolute)
                        .inset(.block, .px(0))
                        .width(.var(ThemeVars.fade))
                        .pointerEvents(.none)
                        .zIndex(4)
                        .media(.print) { .display(.none) }
                }
                .rule(.class(railBlurLeft)) { .inset(.inlineStart, .px(0)) }
                .rule(.class(railBlurRight)) { .inset(.inlineEnd, .px(0)).custom("transform", "scaleX(-1)") }
                .rule(.class(railBlurLeft) > .element("span"), .class(railBlurRight) > .element("span")) {
                    .position(.absolute).inset(.px(0))
                }
            }
        }
    }

    private static var layerRulesSheet: AemiCSS.StyleSheet {
        let blurSpan = (1.0 - blurStartFraction) * 100.0
        var sheet = StyleSheet {}
        for idx in 1 ... layerCount {
            let frac = Double(idx) / Double(layerCount)
            let radius = maxBlurPx * smoothstep(frac)
            let reach = blurSpan * (1.0 - smoothstep(Double(idx - 1) / Double(layerCount)) * 0.82)
            let startHold = reach * 0.18
            let blurValue = "blur(\(fmt(radius, decimals: 2))px)"
            let hdrMask = easedLayerMask(direction: "to bottom", startPct: startHold, endPct: reach)
            let railMask = easedLayerMask(direction: "to right", startPct: startHold, endPct: reach)
            let attrSel = CSSSelector.attr("data-pb", equals: "l\(idx)")
            sheet =
                sheet
                + StyleSheet {
                    .layer(.components) {
                        .rule(.class(mastheadBlur) > attrSel) {
                            .custom("backdrop-filter", blurValue)
                                .custom("-webkit-backdrop-filter", blurValue)
                                .custom("mask-image", hdrMask)
                                .custom("-webkit-mask-image", hdrMask)
                        }
                        .rule(.class(railBlurLeft) > attrSel, .class(railBlurRight) > attrSel) {
                            .custom("backdrop-filter", blurValue)
                                .custom("-webkit-backdrop-filter", blurValue)
                                .custom("mask-image", railMask)
                                .custom("-webkit-mask-image", railMask)
                        }
                    }
                }
        }
        return sheet
    }

    private static var accessibilitySheet: AemiCSS.StyleSheet {
        StyleSheet {
            .layer(.components) {
                .media(.raw("(prefers-reduced-transparency:reduce)")) {
                    .rule(
                        .list([
                            .class(mastheadBlur) > .attr("data-pb"),
                            .class(railBlurLeft),
                            .class(railBlurRight)
                        ])
                    ) { .display(.none) }
                    .rule(.class(mastheadBlur)) { .inset(.px(0)) }
                    .rule(.class(mastheadTint)) { .background(.var(ThemeVars.bg)) }
                    .rule(.class(mastheadStroke)) { .opacity(1).custom("animation", "none") }
                    .rule(.class(ThemeClasses.rail)) {
                        .custom("mask-image", "none").custom("-webkit-mask-image", "none")
                    }
                }
                .media(.raw("(prefers-reduced-motion:reduce)")) {
                    .rule(.class(mastheadStroke)) { .opacity(1).custom("animation", "none") }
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
