internal import AemiCSS
internal import Ampersand

/// Typed CSS tokens and layered stylesheet compiled once at startup into an ``AmpersandThemeBundle``.
@CSSTokens(
    "board-shell",
    "board-header",
    "board-badge",
    "board-badge-alert",
    "board-metrics",
    "board-stat",
    "board-card",
    "board-form",
    "board-field",
    "board-input",
    "board-btn",
    "board-row",
    "board-pill",
    "board-pill-done",
    "board-pill-open",
    "board-stream"
)
enum BoardTheme {
    enum Vars {
        static let bg = CSSVariable<CSSColor>("--b-bg")
        static let surface = CSSVariable<CSSColor>("--b-surface")
        static let border = CSSVariable<CSSColor>("--b-border")
        static let fg = CSSVariable<CSSColor>("--b-fg")
        static let muted = CSSVariable<CSSColor>("--b-muted")
        static let accent = CSSVariable<CSSColor>("--b-accent")
        static let ok = CSSVariable<CSSColor>("--b-ok")
        static let warn = CSSVariable<CSSColor>("--b-warn")
    }

    static let allTokens: [CSSClass] = [
        boardShell, boardHeader, boardBadge, boardBadgeAlert,
        boardMetrics, boardStat, boardCard, boardForm,
        boardField, boardInput, boardBtn, boardRow,
        boardPill, boardPillDone, boardPillOpen, boardStream
    ]

    static func compileBundle() -> AmpersandThemeBundle {
        AmpersandThemeBundle.compile(styleSheet, tokens: allTokens, compactClasses: true)
    }

    static var styleSheet: StyleSheet {
        StyleSheet {
            Layer(.tokens) {
                Rule(.root) {
                    set(Vars.bg, #cssColor("#0f1419"))
                    set(Vars.surface, #cssColor("#161d26"))
                    set(Vars.border, #cssColor("#273241"))
                    set(Vars.fg, #cssColor("#edf2f7"))
                    set(Vars.muted, #cssColor("#90a0b5"))
                    set(Vars.accent, #cssColor("#4da3ff"))
                    set(Vars.ok, #cssColor("#2ec27e"))
                    set(Vars.warn, #cssColor("#f5a524"))
                }
            }
            Layer(.reset) {
                Rule(.universal) { boxSizing(.borderBox) }
                Rule(.element("body")) {
                    margin(0.px)
                    background(Vars.bg)
                    color(Vars.fg)
                    fontFamily(.uiSans)
                }
            }
            Layer(.components) {
                Rule(boardShell) {
                    maxWidth(860.px)
                    margin(.inline, .auto)
                    padding(1.5.rem)
                    display(.grid)
                    gap(1.rem)
                }
                Rule(boardHeader) {
                    display(.flex)
                    justifyContent(.spaceBetween)
                    alignItems(.center)
                }
                Rule(boardBadge) {
                    padding(0.25.rem, 0.65.rem)
                    borderRadius(999.px)
                    fontSize(0.8.rem)
                    background(Vars.ok)
                    color(#cssColor("#07140d"))
                }
                Rule(boardBadgeAlert) {
                    background(Vars.warn)
                    color(#cssColor("#1c1100"))
                }
                Rule(boardMetrics) {
                    display(.grid)
                    gridTemplateColumns(.fr(1), .fr(1), .fr(1))
                    gap(0.75.rem)
                }
                Rule(boardStat) {
                    padding(0.85.rem)
                    borderRadius(10.px)
                    background(Vars.surface)
                    border(1.px, .solid, Vars.border)
                }
                Rule(boardCard) {
                    padding(1.rem)
                    borderRadius(10.px)
                    background(Vars.surface)
                    border(1.px, .solid, Vars.border)
                    display(.grid)
                    gap(0.75.rem)
                }
                Rule(boardForm) {
                    display(.flex)
                    gap(0.6.rem)
                    alignItems(.flexEnd)
                }
                Rule(boardField) {
                    display(.grid)
                    gap(0.3.rem)
                    flex(1)
                    fontSize(0.85.rem)
                    color(Vars.muted)
                }
                Rule(boardInput) {
                    padding(0.55.rem, 0.75.rem)
                    borderRadius(8.px)
                    background(Vars.bg)
                    color(Vars.fg)
                    border(1.px, .solid, Vars.border)
                }
                Rule(boardBtn) {
                    padding(0.55.rem, 1.rem)
                    borderRadius(8.px)
                    background(Vars.accent)
                    color(#cssColor("#061322"))
                    border(0.px, .none, .transparent)
                    cursor(.pointer)
                    fontWeight(.semibold)
                }
                Rule(boardRow) {
                    display(.grid)
                    gridTemplateColumns(.px(64), .fr(1), .px(92), .px(84))
                    alignItems(.center)
                    gap(0.6.rem)
                    padding(0.55.rem, 0.75.rem)
                    borderRadius(8.px)
                    border(1.px, .solid, Vars.border)
                }
                Rule(boardPill) {
                    padding(0.2.rem, 0.55.rem)
                    borderRadius(999.px)
                    fontSize(0.75.rem)
                    textAlign(.center)
                    fontFamily(.uiMono)
                }
                Rule(boardPillOpen) {
                    background(Vars.warn)
                    color(#cssColor("#1c1100"))
                }
                Rule(boardPillDone) {
                    background(Vars.ok)
                    color(#cssColor("#07140d"))
                }
                Rule(boardStream) {
                    fontSize(0.85.rem)
                    color(Vars.muted)
                }
            }
        }
    }
}
