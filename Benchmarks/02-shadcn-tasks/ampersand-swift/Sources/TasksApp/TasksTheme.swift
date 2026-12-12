internal import AemiCSS
internal import Ampersand

/// 100% typed `AemiCSS` theme reproducing the exact `shadcn/ui` v4 Tasks light design tokens,
/// compiled and compacted ONCE at server startup via ``AmpersandThemeBundle``.
@CSSTokens(
    "t-page",
    "t-header",
    "t-title-group",
    "t-avatar",
    "t-toolbar",
    "t-toolbar-left",
    "t-toolbar-right",
    "t-input",
    "t-btn",
    "t-btn-dashed",
    "t-btn-ghost",
    "t-btn-primary",
    "t-btn-icon",
    "t-badge-sep",
    "t-filter-chip",
    "t-chips-host",
    "t-pop-wrap",
    "t-pop",
    "t-pop-right",
    "t-pop-item",
    "t-pop-count",
    "t-pop-sep",
    "t-pop-danger",
    "t-pop-check",
    "t-table-wrap",
    "t-table",
    "t-row-sel",
    "t-col-check",
    "t-col-id",
    "t-col-status",
    "t-col-priority",
    "t-col-actions",
    "t-sort-btn",
    "t-title-cell",
    "t-label-badge",
    "t-title-text",
    "t-icon-cell",
    "t-icon-muted",
    "t-checkbox",
    "t-empty-row",
    "t-footer",
    "t-footer-left",
    "t-footer-right",
    "t-page-size",
    "t-select",
    "t-page-ind",
    "t-pager",
    "t-modal-bg",
    "t-modal",
    "t-modal-field",
    "t-modal-actions",
    "t-hidden"
)
enum TasksTheme {
    enum Vars {
        static let bg = CSSVariable<CSSColor>("--bg")
        static let fg = CSSVariable<CSSColor>("--fg")
        static let muted = CSSVariable<CSSColor>("--muted")
        static let mutedBg = CSSVariable<CSSColor>("--muted-bg")
        static let border = CSSVariable<CSSColor>("--border")
        static let primary = CSSVariable<CSSColor>("--primary")
        static let primaryFg = CSSVariable<CSSColor>("--primary-fg")
        static let hover = CSSVariable<CSSColor>("--hover")
        static let ring = CSSVariable<CSSColor>("--ring")
        static let danger = CSSVariable<CSSColor>("--danger")
    }

    static let allTokens: [CSSClass] = [
        tPage, tHeader, tTitleGroup, tAvatar,
        tToolbar, tToolbarLeft, tToolbarRight,
        tInput, tBtn, tBtnDashed, tBtnGhost, tBtnPrimary, tBtnIcon,
        tBadgeSep, tFilterChip, tChipsHost,
        tPopWrap, tPop, tPopRight, tPopItem, tPopCount, tPopSep, tPopDanger, tPopCheck,
        tTableWrap, tTable, tRowSel,
        tColCheck, tColId, tColStatus, tColPriority, tColActions,
        tSortBtn, tTitleCell, tLabelBadge, tTitleText,
        tIconCell, tIconMuted, tCheckbox, tEmptyRow,
        tFooter, tFooterLeft, tFooterRight, tPageSize, tSelect, tPageInd, tPager,
        tModalBg, tModal, tModalField, tModalActions, tHidden
    ]

    static func compileBundle() -> AmpersandThemeBundle {
        AmpersandThemeBundle.compile(styleSheet, tokens: allTokens, compactClasses: true)
    }

    static var styleSheet: StyleSheet {
        StyleSheet {
            Layer(.tokens) {
                Rule(.root) {
                    set(Vars.bg, #cssColor("#ffffff"))
                    set(Vars.fg, #cssColor("#09090b"))
                    set(Vars.muted, #cssColor("#71717a"))
                    set(Vars.mutedBg, #cssColor("#f4f4f5"))
                    set(Vars.border, #cssColor("#e4e4e7"))
                    set(Vars.primary, #cssColor("#18181b"))
                    set(Vars.primaryFg, #cssColor("#fafafa"))
                    set(Vars.hover, #cssColor("#f4f4f5"))
                    set(Vars.ring, #cssColor("#a1a1aa"))
                    set(Vars.danger, #cssColor("#dc2626"))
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
                    lineHeight(.unitless(1.4))
                }
            }
            Layer(.components) {
                Rule(tPage) {
                    maxWidth(1280.px)
                    margin(.inline, .auto)
                    padding(32.px)
                    display(.flex)
                    flexDirection(.column)
                    gap(28.px)
                }
                Rule(tHeader) {
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.spaceBetween)
                    gap(12.px)
                }
                Rule(tTitleGroup) {
                    display(.flex)
                    flexDirection(.column)
                    gap(4.px)
                }
                Rule(CSSSelector.class(tTitleGroup) >> .element("h2")) {
                    margin(0.px)
                    fontSize(24.px)
                    fontWeight(.semibold)
                    letterSpacing((-0.025).em)
                    lineHeight(.unitless(1.2))
                }
                Rule(CSSSelector.class(tTitleGroup) >> .element("p")) {
                    margin(0.px)
                    color(Vars.muted)
                    fontSize(14.px)
                }
                Rule(tAvatar) {
                    width(34.px)
                    height(34.px)
                    borderRadius(999.px)
                    background(Vars.mutedBg)
                    border(1.px, .solid, Vars.border)
                    display(.inlineFlex)
                    alignItems(.center)
                    justifyContent(.center)
                    fontSize(12.px)
                    fontWeight(.semibold)
                    color(Vars.fg)
                }
                Rule(tToolbar) {
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.spaceBetween)
                    gap(8.px)
                    flexWrap(.wrap)
                }
                Rule(tToolbarLeft) {
                    display(.flex)
                    alignItems(.center)
                    gap(8.px)
                    flexWrap(.wrap)
                }
                Rule(tToolbarRight) {
                    display(.flex)
                    alignItems(.center)
                    gap(8.px)
                    flexWrap(.wrap)
                }
                Rule(tInput) {
                    height(32.px)
                    width(250.px)
                    padding(0.px, 12.px)
                    borderRadius(6.px)
                    border(1.px, .solid, Vars.border)
                    background(Vars.bg)
                    color(Vars.fg)
                    fontSize(13.px)
                    custom("outline", "none")
                    custom("box-shadow", "0 1px 2px rgba(0,0,0,0.03)")
                    Focus { borderColor(Vars.ring) }
                }
                Rule(tBtn) {
                    height(32.px)
                    padding(0.px, 12.px)
                    borderRadius(6.px)
                    border(1.px, .solid, Vars.border)
                    background(Vars.bg)
                    color(Vars.fg)
                    fontSize(13.px)
                    fontWeight(.medium)
                    cursor(.pointer)
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(6.px)
                    custom("box-shadow", "0 1px 2px rgba(0,0,0,0.03)")
                    Hover { background(Vars.hover) }
                }
                Rule(CSSSelector.compound([.class(tBtn), .attribute(name: "disabled", equals: nil)])) {
                    opacity(0.45)
                    cursor(.notAllowed)
                }
                Rule(tBtnDashed) {
                    borderStyle(.dashed)
                }
                Rule(tBtnGhost) {
                    borderColor(.transparent)
                    custom("box-shadow", "none")
                }
                Rule(tBtnPrimary) {
                    background(Vars.primary)
                    color(Vars.primaryFg)
                    borderColor(Vars.primary)
                    Hover { background(#cssColor("#27272a")) }
                }
                Rule(tBtnIcon) {
                    width(32.px)
                    padding(0.px)
                    justifyContent(.center)
                }
                Rule(tChipsHost) {
                    custom("display", "contents")
                }
                Rule(tBadgeSep) {
                    width(1.px)
                    height(14.px)
                    background(Vars.border)
                    margin(0.px, 2.px)
                }
                Rule(tFilterChip) {
                    padding(1.px, 6.px)
                    borderRadius(4.px)
                    background(Vars.mutedBg)
                    fontSize(12.px)
                    fontWeight(.medium)
                    color(Vars.fg)
                }
                Rule(tPopWrap) {
                    position(.relative)
                    display(.inlineBlock)
                }
                Rule(tPop) {
                    position(.absolute)
                    insetBlockStart(38.px)
                    insetInlineStart(0.px)
                    zIndex(40)
                    minWidth(200.px)
                    background(Vars.bg)
                    border(1.px, .solid, Vars.border)
                    borderRadius(8.px)
                    padding(6.px)
                    custom("box-shadow", "0 10px 25px rgba(0,0,0,0.08), 0 2px 6px rgba(0,0,0,0.04)")
                }
                Rule(tPopRight) {
                    insetInlineStart(.auto)
                    insetInlineEnd(0.px)
                    minWidth(170.px)
                }
                Rule(tPopItem) {
                    width(100.pct)
                    border(0.px, .none, .transparent)
                    background(.transparent)
                    color(Vars.fg)
                    padding(6.px, 8.px)
                    borderRadius(5.px)
                    fontSize(13.px)
                    cursor(.pointer)
                    display(.flex)
                    alignItems(.center)
                    gap(8.px)
                    textAlign(.left)
                    Hover { background(Vars.hover) }
                }
                Rule(tPopCheck) {
                    width(15.px)
                    display(.inlineFlex)
                }
                Rule(tPopCount) {
                    marginInlineStart(.auto)
                    fontSize(12.px)
                    color(Vars.muted)
                    fontVariantNumeric(.tabularNums)
                }
                Rule(tPopSep) {
                    height(1.px)
                    background(Vars.border)
                    margin(4.px, 0.px)
                }
                Rule(tPopDanger) {
                    color(Vars.danger)
                }
                Rule(tTableWrap) {
                    border(1.px, .solid, Vars.border)
                    borderRadius(8.px)
                    background(Vars.bg)
                }
                Rule(tTable) {
                    width(100.pct)
                    borderCollapse(.collapse)
                    custom("table-layout", "fixed")
                }
                Rule(CSSSelector.class(tTable) >> .element("th")) {
                    height(40.px)
                    padding(0.px, 12.px)
                    textAlign(.left)
                    fontSize(13.px)
                    fontWeight(.medium)
                    color(Vars.muted)
                    border(.bottom, 1.px, .solid, Vars.border)
                    whiteSpace(.nowrap)
                }
                Rule(CSSSelector.class(tTable) >> .element("td")) {
                    height(44.px)
                    padding(0.px, 12.px)
                    border(.bottom, 1.px, .solid, Vars.border)
                    fontSize(13.5.px)
                    custom("vertical-align", "middle")
                }
                Rule(
                    ((CSSSelector.class(tTable) >> .element("tbody"))
                        >> CSSSelector.compound([.element("tr"), .pseudoClass("last-child")]))
                        >> .element("td")
                ) {
                    border(.bottom, 0.px, .none, .transparent)
                }
                Rule((CSSSelector.class(tTable) >> .element("tbody")) >> .element("tr")) {
                    Hover { background(#cssColor("#fafafa")) }
                }
                Rule(tRowSel) {
                    background(Vars.mutedBg)
                }
                Rule(tColCheck) { width(42.px) }
                Rule(tColId) {
                    width(108.px)
                    fontVariantNumeric(.tabularNums)
                }
                Rule(CSSSelector.class(tTable) >> .class(tColId)) {
                    color(Vars.fg)
                }
                Rule(tColStatus) { width(142.px) }
                Rule(tColPriority) { width(118.px) }
                Rule(CSSSelector.class(tTable) >> .class(tColActions)) {
                    width(48.px)
                    textAlign(.right)
                }
                Rule(tSortBtn) {
                    border(0.px, .none, .transparent)
                    background(.transparent)
                    color(.inherit)
                    fontSize(13.px)
                    fontWeight(.medium)
                    cursor(.pointer)
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(5.px)
                    padding(4.px, 6.px)
                    marginInlineStart((-6).px)
                    borderRadius(5.px)
                    Hover {
                        background(Vars.hover)
                        color(Vars.fg)
                    }
                }
                Rule(tTitleCell) {
                    display(.flex)
                    alignItems(.center)
                    gap(8.px)
                    minWidth(0.px)
                }
                Rule(tLabelBadge) {
                    padding(1.px, 7.px)
                    borderRadius(5.px)
                    border(1.px, .solid, Vars.border)
                    background(Vars.bg)
                    fontSize(12.px)
                    fontWeight(.medium)
                    color(Vars.fg)
                }
                Rule(tTitleText) {
                    fontWeight(.medium)
                    overflow(.hidden)
                    textOverflow(.ellipsis)
                    whiteSpace(.nowrap)
                }
                Rule(tIconCell) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(7.px)
                    color(Vars.fg)
                }
                Rule(tIconMuted) {
                    color(Vars.muted)
                    display(.inlineFlex)
                }
                Rule(tCheckbox) {
                    width(15.px)
                    height(15.px)
                    cursor(.pointer)
                    margin(0.px)
                    custom("accent-color", "var(--primary)")
                    custom("vertical-align", "middle")
                }
                Rule(tEmptyRow) {
                    textAlign(.center)
                    color(Vars.muted)
                    padding(36.px, 12.px)
                }
                Rule(tFooter) {
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.spaceBetween)
                    padding(0.px, 4.px)
                    gap(12.px)
                    flexWrap(.wrap)
                }
                Rule(tFooterLeft) {
                    color(Vars.muted)
                    fontSize(13.px)
                }
                Rule(tFooterRight) {
                    display(.flex)
                    alignItems(.center)
                    gap(24.px)
                }
                Rule(tPageSize) {
                    display(.flex)
                    alignItems(.center)
                    gap(8.px)
                    fontSize(13.px)
                    fontWeight(.medium)
                }
                Rule(tSelect) {
                    height(32.px)
                    padding(0.px, 8.px)
                    borderRadius(6.px)
                    border(1.px, .solid, Vars.border)
                    background(Vars.bg)
                    color(Vars.fg)
                    fontSize(13.px)
                }
                Rule(tPageInd) {
                    fontSize(13.px)
                    fontWeight(.medium)
                    minWidth(96.px)
                    textAlign(.center)
                }
                Rule(tPager) {
                    display(.flex)
                    alignItems(.center)
                    gap(6.px)
                }
                Rule(tModalBg) {
                    position(.fixed)
                    inset(0.px)
                    background(#cssColor("#09090b73"))
                    zIndex(60)
                    display(.flex)
                    alignItems(.center)
                    justifyContent(.center)
                }
                Rule(tModal) {
                    width(420.px)
                    background(Vars.bg)
                    border(1.px, .solid, Vars.border)
                    borderRadius(10.px)
                    padding(20.px)
                    display(.flex)
                    flexDirection(.column)
                    gap(14.px)
                    custom("box-shadow", "0 20px 50px rgba(0,0,0,0.18)")
                }
                Rule(CSSSelector.class(tModal) >> .element("h3")) {
                    margin(0.px)
                    fontSize(17.px)
                    fontWeight(.semibold)
                }
                Rule(tModalField) {
                    display(.flex)
                    flexDirection(.column)
                    gap(6.px)
                    fontSize(13.px)
                    fontWeight(.medium)
                }
                Rule(CSSSelector.class(tModalField) >> .class(tInput)) { width(100.pct) }
                Rule(CSSSelector.class(tModalField) >> .class(tSelect)) { width(100.pct) }
                Rule(tModalActions) {
                    display(.flex)
                    justifyContent(.end)
                    gap(8.px)
                }
                Rule(tHidden) {
                    display(.none)
                }
            }
        }
    }
}
