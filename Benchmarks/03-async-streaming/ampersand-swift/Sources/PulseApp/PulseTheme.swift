internal import AemiCSS
internal import Ampersand

@CSSTokens(
    "p-shell",
    "p-top",
    "p-sub",
    "p-badge",
    "p-grid-kpi",
    "p-grid-2",
    "p-card",
    "p-card-head",
    "p-lat-pill",
    "p-kpi-val",
    "p-kpi-lbl",
    "p-bar-row",
    "p-bar-track",
    "p-bar-fill",
    "p-bar-val",
    "p-row",
    "p-pill",
    "p-pill-ok",
    "p-pill-warn",
    "p-pill-high",
    "p-skel",
    "p-w22",
    "p-w41",
    "p-w68",
    "p-w81",
    "p-w94"
)
enum PulseTheme {
    enum Vars {
        static let bg = CSSVariable<CSSColor>("--bg")
        static let surface = CSSVariable<CSSColor>("--surface")
        static let border = CSSVariable<CSSColor>("--border")
        static let fg = CSSVariable<CSSColor>("--fg")
        static let muted = CSSVariable<CSSColor>("--muted")
        static let ok = CSSVariable<CSSColor>("--ok")
        static let warn = CSSVariable<CSSColor>("--warn")
        static let danger = CSSVariable<CSSColor>("--danger")
        static let accent = CSSVariable<CSSColor>("--accent")
    }

    static let allTokens: [CSSClass] = [
        pShell, pTop, pSub, pBadge,
        pGridKpi, pGrid2, pCard, pCardHead,
        pLatPill, pKpiVal, pKpiLbl,
        pBarRow, pBarTrack, pBarFill, pBarVal,
        pRow, pPill, pPillOk, pPillWarn, pPillHigh,
        pSkel, pW22, pW41, pW68, pW81, pW94
    ]

    static func compileBundle() -> AmpersandThemeBundle {
        AmpersandThemeBundle.compile(styleSheet, tokens: allTokens, compactClasses: true)
    }

    static var styleSheet: StyleSheet {
        StyleSheet {
            Layer(.tokens) {
                Rule(.root) {
                    set(Vars.bg, #cssColor("#0b0f14"))
                    set(Vars.surface, #cssColor("#121821"))
                    set(Vars.border, #cssColor("#232e3d"))
                    set(Vars.fg, #cssColor("#edf2f7"))
                    set(Vars.muted, #cssColor("#8a9bb0"))
                    set(Vars.ok, #cssColor("#2ec27e"))
                    set(Vars.warn, #cssColor("#f5a524"))
                    set(Vars.danger, #cssColor("#ef4444"))
                    set(Vars.accent, #cssColor("#4da3ff"))
                }
            }
            Layer(.reset) {
                Rule(.universal) { boxSizing(.borderBox) }
                Rule(.element("body")) {
                    margin(0.px)
                    background(Vars.bg)
                    color(Vars.fg)
                    fontFamily(.uiSans)
                    fontSize(14.px)
                    lineHeight(.unitless(1.45))
                }
            }
            Layer(.components) {
                Rule(pShell) {
                    maxWidth(1200.px)
                    margin(.inline, .auto)
                    padding(24.px)
                    display(.grid)
                    gap(16.px)
                }
                Rule(pTop) {
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.spaceBetween)
                    gap(12.px)
                    border(.bottom, 1.px, .solid, Vars.border)
                    paddingBlockEnd(14.px)
                }
                Rule(CSSSelector.class(pTop) >> .element("h1")) {
                    margin(0.px)
                    fontSize(20.px)
                    fontWeight(.semibold)
                    letterSpacing((-0.02).em)
                }
                Rule(pSub) {
                    color(Vars.muted)
                    fontSize(13.px)
                    marginBlockStart(2.px)
                }
                Rule(pBadge) {
                    padding(4.px, 10.px)
                    borderRadius(999.px)
                    fontSize(12.px)
                    fontWeight(.semibold)
                    background(#cssColor("#1a2636"))
                    color(Vars.accent)
                    border(1.px, .solid, Vars.border)
                }
                Rule(pGridKpi) {
                    display(.grid)
                    gridTemplateColumns(.fr(1), .fr(1), .fr(1), .fr(1))
                    gap(12.px)
                }
                Rule(pGrid2) {
                    display(.grid)
                    gridTemplateColumns(.fr(1), .fr(1))
                    gap(16.px)
                }
                Rule(pCard) {
                    background(Vars.surface)
                    border(1.px, .solid, Vars.border)
                    borderRadius(10.px)
                    padding(16.px)
                    display(.grid)
                    gap(10.px)
                }
                Rule(pCardHead) {
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.spaceBetween)
                    fontSize(13.px)
                    fontWeight(.semibold)
                    color(Vars.muted)
                    textTransform(.uppercase)
                    letterSpacing(0.04.em)
                }
                Rule(pLatPill) {
                    fontFamily(.uiMono)
                    fontSize(11.px)
                    padding(2.px, 7.px)
                    borderRadius(999.px)
                    background(#cssColor("#182433"))
                    color(Vars.ok)
                    border(1.px, .solid, Vars.border)
                }
                Rule(pKpiVal) {
                    fontSize(24.px)
                    fontWeight(.bold)
                    fontVariantNumeric(.tabularNums)
                }
                Rule(pKpiLbl) {
                    fontSize(12.px)
                    color(Vars.muted)
                }
                Rule(pBarRow) {
                    display(.grid)
                    gridTemplateColumns(.px(42), .fr(1), .px(68))
                    alignItems(.center)
                    gap(10.px)
                    fontSize(13.px)
                }
                Rule(pBarTrack) {
                    height(8.px)
                    borderRadius(999.px)
                    background(#cssColor("#1b2431"))
                    overflow(.hidden)
                }
                Rule(pBarFill) {
                    height(100.pct)
                    background(Vars.accent)
                    borderRadius(999.px)
                }
                Rule(pBarVal) {
                    textAlign(.right)
                    fontVariantNumeric(.tabularNums)
                }
                Rule(pW22) { width(22.pct) }
                Rule(pW41) { width(41.pct) }
                Rule(pW68) { width(68.pct) }
                Rule(pW81) { width(81.pct) }
                Rule(pW94) { width(94.pct) }
                Rule(pRow) {
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.spaceBetween)
                    gap(10.px)
                    padding(8.px, 0.px)
                    border(.bottom, 1.px, .solid, Vars.border)
                    fontSize(13.px)
                }
                Rule(CSSSelector.compound([.class(pRow), .pseudoClass("last-child")])) {
                    border(.bottom, 0.px, .none, .transparent)
                }
                Rule(pPill) {
                    padding(2.px, 8.px)
                    borderRadius(999.px)
                    fontSize(11.px)
                    fontWeight(.semibold)
                    fontFamily(.uiMono)
                }
                Rule(pPillOk) {
                    background(#cssColor("#0f2e22"))
                    color(Vars.ok)
                }
                Rule(pPillWarn) {
                    background(#cssColor("#33250c"))
                    color(Vars.warn)
                }
                Rule(pPillHigh) {
                    background(#cssColor("#381418"))
                    color(Vars.danger)
                }
                Rule(pSkel) {
                    color(Vars.muted)
                    fontSize(13.px)
                    padding(14.px, 0.px)
                    fontStyle(.italic)
                }
            }
        }
    }
}
