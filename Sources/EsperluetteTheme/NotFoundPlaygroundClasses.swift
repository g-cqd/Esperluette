public import AemiCSS

/// Scoped CSS tokens and Swiss-editorial styles for ``NotFoundPlayground`` (tree-shaken to 0 bytes
/// on routes/sites that do not render the playground).
@CSSTokens(
    "es-nf",
    "es-nf-head",
    "es-nf-hint",
    "es-nf-stage",
    "es-nf-log",
    "es-nf-form",
    "es-nf-prompt",
    "es-nf-input",
    "es-nf-actions",
    "es-nf-btn",
    "es-nf-pad",
    "es-nf-sr"
)
public enum NotFoundPlaygroundClasses {
    public static var styleSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(esNf) {
                    margin(.blockStart, ThemeVars.space5)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(12.px)
                    background(ThemeVars.surface)
                    overflow(.hidden)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.8125.rem)
                    lineHeight(.unitless(1.55))
                    Supports(.supportsCornerShape(.squircle)) {
                        cornerShape(.squircle)
                        borderRadius(16.px)
                    }
                    Media(.print) { display(.none) }
                }
                Rule(esNfHead) {
                    display(.flex)
                    justifyContent(.spaceBetween)
                    alignItems(.center)
                    gap(ThemeVars.space3)
                    padding(0.55.rem, 0.9.rem)
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                    background(ThemeVars.surface2)
                    color(ThemeVars.muted)
                    fontSize(0.75.rem)
                }
                Rule(esNfHint) {
                    color(ThemeVars.muted)
                    fontSize(0.75.rem)
                }
                Rule(esNfStage) {
                    margin(.zero)
                    padding(0.95.rem, 1.0.rem)
                    overflowX(.auto)
                    color(ThemeVars.fg)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.75.rem)
                    lineHeight(.unitless(1.3))
                    whiteSpace(.pre)
                }
                Rule(esNfLog) {
                    margin(.zero)
                    padding(0.0.rem, 1.0.rem, 0.75.rem)
                    color(ThemeVars.muted)
                    fontSize(0.78.rem)
                    whiteSpace(.preWrap)
                    Qualifier(.attr("hidden")) { display(.none) }
                }
                Rule(esNfForm, esNfActions) {
                    display(.flex)
                    alignItems(.center)
                    gap(0.45.rem)
                    padding(0.55.rem, 0.9.rem)
                    border(.blockStart, 1.px, .solid, .var(ThemeVars.rule))
                }
                Rule(esNfActions) {
                    flexWrap(.wrap)
                }
                Rule(esNfPrompt) {
                    color(ThemeVars.muted)
                    flexNone()
                }
                Rule(esNfInput) {
                    width(100.pct)
                    border(.zero, .none, .transparent)
                    background(.transparent)
                    color(ThemeVars.fg)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.8125.rem)
                    lineHeight(.unitless(1.5))
                    padding(.zero)
                    outline(.zero, .none, .transparent)
                }
                Rule(esNfBtn) {
                    display(.inlineFlex)
                    alignItems(.center)
                    justifyContent(.center)
                    minHeight(28.px)
                    padding(.inline, 0.65.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(7.px)
                    background(.transparent)
                    color(ThemeVars.muted)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.75.rem)
                    cursor(.pointer)
                    transition(
                        .item(property: "color", duration: 140.ms),
                        .item(property: "background-color", duration: 140.ms)
                    )
                    Media(.raw("(prefers-reduced-motion:reduce)")) { transitionNone() }
                    Media(.raw("(hover:hover) and (pointer:fine)")) {
                        Hover {
                            color(ThemeVars.fg)
                            background(.colorMix(in: .oklab, .var(ThemeVars.fg), 6, .transparent))
                        }
                    }
                }
                Rule(esNfPad) {
                    display(.flex)
                    alignItems(.center)
                    gap(0.35.rem)
                    margin(.inlineStart, .auto)
                    Qualifier(.attr("hidden")) { display(.none) }
                }
                Rule(esNfSr) {
                    position(.absolute)
                    width(1.px)
                    height(1.px)
                    overflow(.hidden)
                    clipPath(.inset(50.pct))
                    whiteSpace(.nowrap)
                }
            }
        }
    }
}
