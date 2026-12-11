internal import Esperluette

@CSSTokens(
    "docs-brand-wrap",
    "docs-brand",
    "docs-monogram",
    "docs-version",
    "docs-workspace",
    "docs-sidebar",
    "docs-sidebar-nav",
    "docs-side-group",
    "docs-side-label",
    "docs-side-list",
    "docs-side-link",
    "docs-center",
    "docs-main",
    "docs-landing",
    "docs-drawer",
    "docs-toc-drawer",
    "docs-toc-rail",
    "docs-toc-nav",
    "docs-toc-label",
    "docs-toc-list",
    "docs-toc-sub",
    "docs-hero",
    "docs-eyebrow",
    "docs-hero-actions",
    "docs-page-head",
    "docs-lede",
    "docs-section",
    "docs-rail-head",
    "docs-rail-card",
    "docs-grid",
    "docs-card",
    "docs-card-title",
    "docs-card-eyebrow",
    "docs-card-summary",
    "docs-card-meta",
    "docs-crumbs",
    "docs-prose",
    "docs-pager",
    "docs-pager-card",
    "docs-pager-next",
    "docs-pager-label",
    "docs-pager-title",
    "docs-footer",
    "docs-footer-links",
    "docs-footer-meta"
)
enum DocsTheme {
    static var displayTitleSize: CSSLength {
        .clamp(
            min: .rem(1.85),
            preferred: .calc(.rem(1.25) + .vw(2.4)),
            max: .rem(2.75)
        )
    }

    static func squircleRadius(_ radius: CSSLength) -> CSSRuleItem {
        CSSRuleItem.supports(.supportsCornerShape(.squircle)) {
            .cornerShape(.squircle).borderRadius(radius)
        }
    }

    static var styleSheet: AemiCSS.StyleSheet {
        ThemeStyleSheet.base + chromeAndWorkspaceSheet + contentSheet + proseSheet + hoverAndTouchSheet
    }

    private static var chromeAndWorkspaceSheet: AemiCSS.StyleSheet {
        let activeBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 7.5, .transparent)
        return StyleSheet {
            Layer(.overrides) {
                Rule(.root) {
                    set(ThemeVars.measure, 76.rem)
                }
                Rule(ThemeClasses.masthead) {
                    CSSRuleItem.paddingBlock(1.0.rem, 0.9.rem)
                    margin(.blockEnd, 1.5.rem)
                }
                Rule(docsBrandWrap) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(0.65.rem)
                }
                Rule(docsBrand) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(0.45.rem)
                    fontFamily(ThemeVars.fontDisplay)
                    fontSize(0.95.rem)
                    fontWeight(.semibold)
                    letterSpacing(-0.02.em)
                    textDecoration(.none)
                    color(ThemeVars.fg)
                }
                Rule(docsMonogram) {
                    display(.inlineFlex)
                    alignItems(.center)
                    justifyContent(.center)
                    width(1.45.rem)
                    height(1.45.rem)
                    borderRadius(6.px)
                    background(ThemeVars.fg)
                    color(ThemeVars.bg)
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.8.rem)
                    fontWeight(.semibold)
                    squircleRadius(8.px)
                }
                Rule(docsVersion) {
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.72.rem)
                    fontVariantNumeric(.tabularNums)
                    color(ThemeVars.muted)
                    background(ThemeVars.surface2)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(999.px)
                    padding(0.12.rem, 0.5.rem)
                }
            }
            Layer(.layout) {
                Rule(docsLanding) {
                    maxWidth(56.rem)
                    margin(.inline, .auto)
                    padding(.blockStart, 1.25.rem)
                }
                Rule(docsWorkspace) {
                    display(.grid)
                    gridTemplateColumns(.length(15.rem), .minmax(.zero, 44.rem), .length(13.5.rem))
                    gap(.column, 2.75.rem)
                    alignItems(.start)
                    Media(.maxWidth(74.rem)) {
                        gridTemplateColumns(.length(15.rem), .minmax(.zero, 1.fr))
                    }
                    Media(.maxWidth(58.rem)) {
                        gridTemplateColumns(.minmax(.zero, 1.fr))
                    }
                }
                Rule(docsSidebar) {
                    position(.sticky)
                    inset(.blockStart, 4.75.rem)
                    maxHeight(.calc("100vh - 5.5rem"))
                    overflowY(.auto)
                    padding(.blockEnd, 2.rem)
                    padding(.inlineEnd, 1.25.rem)
                    border(.inlineEnd, 1.px, .solid, .var(ThemeVars.rule))
                    Media(.maxWidth(58.rem)) { display(.none) }
                    Media(.print) { display(.none) }
                }
                Rule(docsCenter) {
                    minWidth(.zero)
                }
                Rule(docsMain) {
                    minWidth(.zero)
                }
                Rule(docsTocRail) {
                    position(.sticky)
                    inset(.blockStart, 4.75.rem)
                    maxHeight(.calc("100vh - 5.5rem"))
                    overflowY(.auto)
                    padding(.blockEnd, 2.rem)
                    Media(.maxWidth(74.rem)) { display(.none) }
                    Media(.print) { display(.none) }
                }
            }
            Layer(.components) {
                Rule(docsSidebarNav) {
                    display(.flex)
                    flexDirection(.column)
                    gap(1.5.rem)
                }
                Rule(docsSideGroup) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.45.rem)
                }
                Rule(docsSideLabel, docsTocLabel) {
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.7.rem)
                    fontWeight(.semibold)
                    letterSpacing(0.08.em)
                    textTransform(.uppercase)
                    color(ThemeVars.muted)
                    margin(.blockEnd, 0.25.rem)
                }
                Rule(docsSideList) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.15.rem)
                }
                Rule(docsSideLink) {
                    ThemeStyleSheet.squircleRowHighlight
                    display(.block)
                    padding(0.44.rem, 0.72.rem)
                    fontSize(0.875.rem)
                    lineHeight(.unitless(1.35))
                    color(ThemeVars.muted)
                    textDecoration(.none)
                    Hover { color(ThemeVars.fg) }
                    Qualifier(.attr("aria-current", equals: "page")) {
                        color(ThemeVars.fg)
                        fontWeight(.medium)
                        background(activeBg)
                        borderRadius(10.px)
                        squircleRadius(13.px)
                    }
                }
                Rule(docsDrawer, docsTocDrawer) {
                    display(.none)
                    margin(.blockEnd, 1.25.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    background(ThemeVars.surface)
                    padding(0.65.rem, 0.95.rem)
                    squircleRadius(14.px)
                    Media(.print) { display(.none) }
                    Descendant(.element("summary")) {
                        cursor(.pointer)
                        fontFamily(ThemeVars.fontMono)
                        fontSize(0.78.rem)
                        fontWeight(.medium)
                        color(ThemeVars.fg)
                    }
                }
                Rule(docsDrawer) {
                    Media(.maxWidth(58.rem)) { display(.block) }
                }
                Rule(docsTocDrawer) {
                    Media(.maxWidth(74.rem)) { display(.block) }
                }
                Rule(docsTocNav) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.5.rem)
                }
                Rule(docsTocList) {
                    display(.flex)
                    flexDirection(.column)
                    gap(0.2.rem)
                    border(.inlineStart, 1.px, .solid, .var(ThemeVars.rule))
                    padding(.inlineStart, 0.65.rem)
                    fontSize(0.8125.rem)
                    lineHeight(.unitless(1.4))
                    Descendant(.element("a")) {
                        ThemeStyleSheet.squircleRowHighlight
                        display(.block)
                        padding(0.28.rem, 0.55.rem)
                        color(ThemeVars.muted)
                        textDecoration(.none)
                        Hover { color(ThemeVars.fg) }
                    }
                }
                Rule(docsTocSub) {
                    padding(.inlineStart, 0.7.rem)
                }
            }
        }
    }
}
