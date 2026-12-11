internal import Esperluette

@CSSTokens(
    "docs-topbar",
    "docs-topbar-inner",
    "docs-brand-wrap",
    "docs-brand",
    "docs-monogram",
    "docs-version",
    "docs-topnav",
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
    static var styleSheet: AemiCSS.StyleSheet {
        ThemeStyleSheet.base + chromeSheet + workspaceSheet + contentSheet + proseSheet
    }

    private static var chromeSheet: AemiCSS.StyleSheet {
        let glassBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.bg), 86, .transparent)
        return StyleSheet {
            Layer(.components) {
                Rule(docsTopbar) {
                    position(.sticky)
                    inset(.blockStart, .zero)
                    zIndex(40)
                    background(glassBg)
                    custom("backdrop-filter", "blur(14px)")
                    custom("-webkit-backdrop-filter", "blur(14px)")
                    border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
                }
                Rule(docsTopbarInner) {
                    maxWidth(78.rem)
                    margin(.inline, .auto)
                    padding(0.75.rem, .var(ThemeVars.gutter))
                    display(.flex)
                    justifyContent(.spaceBetween)
                    alignItems(.center)
                    gap(ThemeVars.space4)
                }
                Rule(docsBrandWrap) {
                    display(.flex)
                    alignItems(.center)
                    gap(0.6.rem)
                }
                Rule(docsBrand) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(0.45.rem)
                    fontFamily(ThemeVars.fontDisplay)
                    fontSize(0.95.rem)
                    fontWeight(.semibold)
                    letterSpacing(-0.015.em)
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
                }
                Rule(docsVersion) {
                    fontFamily(ThemeVars.fontMono)
                    fontSize(0.72.rem)
                    color(ThemeVars.muted)
                    background(ThemeVars.surface2)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(999.px)
                    padding(0.12.rem, 0.5.rem)
                }
                Rule(docsTopnav) {
                    display(.flex)
                    alignItems(.center)
                    gap(ThemeVars.space4)
                    fontSize(0.875.rem)
                    color(ThemeVars.muted)
                    Descendant(.element("a")) {
                        textDecoration(.none)
                        fontWeight(.medium)
                        transition("color", 140.ms, .ease)
                        Hover { color(ThemeVars.fg) }
                        Qualifier(.attr("aria-current")) { color(ThemeVars.fg) }
                    }
                }
            }
        }
    }

    private static var workspaceSheet: AemiCSS.StyleSheet {
        let activeBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 7, .transparent)
        let hoverBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 4, .transparent)
        return StyleSheet {
            Layer(.layout) {
                Rule(docsLanding) {
                    width(.min(100.pct - 2 * ThemeVars.gutter, 58.rem))
                    margin(.inline, .auto)
                    CSSRuleItem.paddingBlock(2.75.rem, 5.rem)
                }
                Rule(docsWorkspace) {
                    maxWidth(78.rem)
                    margin(.inline, .auto)
                    padding(.inline, ThemeVars.gutter)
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
                    inset(.blockStart, 3.6.rem)
                    maxHeight(.calc("100vh - 4rem"))
                    overflowY(.auto)
                    CSSRuleItem.paddingBlock(2.rem, 2.5.rem)
                    padding(.inlineEnd, 1.25.rem)
                    border(.inlineEnd, 1.px, .solid, .var(ThemeVars.rule))
                    Media(.maxWidth(58.rem)) { display(.none) }
                }
                Rule(docsCenter) {
                    minWidth(.zero)
                    CSSRuleItem.paddingBlock(2.rem, 5.rem)
                }
                Rule(docsMain) {
                    minWidth(.zero)
                }
                Rule(docsTocRail) {
                    position(.sticky)
                    inset(.blockStart, 3.6.rem)
                    maxHeight(.calc("100vh - 4rem"))
                    overflowY(.auto)
                    CSSRuleItem.paddingBlock(2.rem, 2.5.rem)
                    Media(.maxWidth(74.rem)) { display(.none) }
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
                    display(.block)
                    padding(0.42.rem, 0.7.rem)
                    borderRadius(7.px)
                    fontSize(0.875.rem)
                    lineHeight(.unitless(1.35))
                    color(ThemeVars.muted)
                    textDecoration(.none)
                    transition(
                        .item(property: "color", duration: 140.ms),
                        .item(property: "background-color", duration: 140.ms)
                    )
                    Hover {
                        color(ThemeVars.fg)
                        background(hoverBg)
                    }
                    Qualifier(.attr("aria-current", equals: "page")) {
                        color(ThemeVars.fg)
                        fontWeight(.medium)
                        background(activeBg)
                    }
                }
                Rule(docsDrawer, docsTocDrawer) {
                    display(.none)
                    margin(.blockEnd, 1.25.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(10.px)
                    background(ThemeVars.surface)
                    padding(0.65.rem, 0.95.rem)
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
                    gap(0.35.rem)
                    border(.inlineStart, 1.px, .solid, .var(ThemeVars.rule))
                    padding(.inlineStart, 0.85.rem)
                    fontSize(0.8125.rem)
                    lineHeight(.unitless(1.4))
                    Descendant(.element("a")) {
                        color(ThemeVars.muted)
                        textDecoration(.none)
                        transition("color", 140.ms, .ease)
                        Hover { color(ThemeVars.fg) }
                    }
                }
                Rule(docsTocSub) {
                    padding(.inlineStart, 0.75.rem)
                }
            }
        }
    }
}
