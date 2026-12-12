public import AemiCSS

extension ThemeClasses {
    /// Unstyled semantic list class (`list-style-type: ""` hides visual bullets while preserving
    /// WebKit VoiceOver `list` semantics without triggering W3C Nu's redundant `role="list"` warning).
    public static let plainList = CSSClass("es-plain-list")
}

/// Typed `AemiCSS.StyleSheet` implementing the unified Swiss Ledger / Shelf theme
/// using the Esperluette + AemiCSS v3 statement-based DSL.
public enum ThemeStyleSheet {
    private static var fontStacks:
        (
            sans: CSSTypographyValue.FontFamily,
            display: CSSTypographyValue.FontFamily,
            mono: CSSTypographyValue.FontFamily
        )
    {
        (
            sans: .stack([
                .appleSystem, .blinkMacSystemFont, .named("SF Pro Text"), .named("SF Pro Web"),
                .named("Inter Web"), .systemUI, .sansSerif
            ]),
            display: .stack([
                .appleSystem, .blinkMacSystemFont, .named("SF Pro Display"), .named("SF Pro Web"),
                .named("Inter Display Web"), .named("Inter Web"), .sansSerif
            ]),
            mono: .stack([
                .uiMonospace, .named("SF Mono"), .named("SF Mono Web"), .named("Fragment Mono"),
                .named("Menlo"), .named("Consolas"), .monospace
            ])
        )
    }

    private static let palette: [(CSSVariable<CSSColor>, String, String)] = [
        (ThemeVars.bg, "#fbfbf9", "#121211"),
        (ThemeVars.surface, "#ffffff", "#1a1a19"),
        (ThemeVars.surface2, "#f3f2ef", "#20201f"),
        (ThemeVars.fg, "#141413", "#ecebe8"),
        (ThemeVars.muted, "#5c5b57", "#a1a09b"),
        (ThemeVars.faint, "#a9a8a3", "#5f5e5a"),
        (ThemeVars.rule, "#e6e5e1", "#262624")
    ]

    private static let spaceScale: [(CSSVariable<CSSLength>, Double)] = [
        (ThemeVars.space1, 0.25), (ThemeVars.space2, 0.5), (ThemeVars.space3, 0.75),
        (ThemeVars.space4, 1.0), (ThemeVars.space5, 1.5), (ThemeVars.space6, 2.5),
        (ThemeVars.space7, 4.0)
    ]

    private static var touchQuery: CSSMediaQuery { .pointerCoarse || .maxWidth(40.rem) }

    private static var staticMasthead: CSSRuleItem {
        CSSRuleItem.position(.static)
            .margin(.inline, .zero)
            .padding(.inline, .zero)
            .border(.blockEnd, 1.px, .solid, .var(ThemeVars.rule))
    }

    public static var base: AemiCSS.StyleSheet {
        tokensAndResetSheet + baseAndLayoutSheet + componentsSheet + ProgressiveBlur.styleSheet
            + LocaleNavigationClasses.styleSheet + ResponsiveImageClasses.styleSheet
            + NotFoundPlaygroundClasses.styleSheet + CodeHighlightStyleSheet.styleSheet
            + MarkdownTableStyleSheet.styleSheet + hoverPills + contrastAccessibilitySheet
    }

    private static var tokensAndResetSheet: AemiCSS.StyleSheet {
        StyleSheet {
            LayerOrder(.reset, .tokens, .base, .layout, .components, .overrides, .touch, .print)
            FontFace(family: "SF Pro Web", url: "/assets/fonts/SFPro.woff2", weight: .range(1, 1000))
            FontFace(
                family: "SF Pro Web",
                url: "/assets/fonts/SFPro-Italic.woff2",
                weight: .range(1, 1000),
                style: .italic
            )
            FontFace(family: "SF Mono Web", url: "/assets/fonts/SFMono.woff2", weight: .range(1, 1000))
            FontFace(
                family: "SF Mono Web",
                url: "/assets/fonts/SFMono-Italic.woff2",
                weight: .range(1, 1000),
                style: .italic
            )
            FontFace(family: "Inter Web", url: "/assets/fonts/InterVariable.woff2", weight: .range(100, 900))
            FontFace(
                family: "Inter Web",
                url: "/assets/fonts/InterVariable-Italic.woff2",
                weight: .range(100, 900),
                style: .italic
            )

            Layer(.reset) {
                Rule(.universal, .universal.before, .universal.after) { boxSizing(.borderBox) }
                Rule(.element("html")) { overflow(.x, .clip) }
                Rule(
                    .element("body"),
                    .element("h1"),
                    .element("h2"),
                    .element("h3"),
                    .element("h4"),
                    .element("p"),
                    .element("ul"),
                    .element("ol"),
                    .element("dl"),
                    .element("dd"),
                    .element("figure"),
                    .element("blockquote")
                ) { margin(.zero) }
                Rule(.element("img"), .element("svg")) {
                    display(.block)
                    maxWidth(100.pct)
                }
            }

            Layer(.tokens) {
                Rule(.root) {
                    colorScheme(.lightDark)
                    for (token, light, dark) in palette {
                        set(token, .lightDark(.validatedHex(light), .validatedHex(dark)))
                    }
                    set(ThemeVars.fontSans, fontStacks.sans)
                    set(ThemeVars.fontDisplay, fontStacks.display)
                    set(ThemeVars.fontMono, fontStacks.mono)
                    set(ThemeVars.measure, 44.rem)
                    set(ThemeVars.gutter, .max(1.25.rem, .env("safe-area-inset-left")))
                    set(ThemeVars.trackSmall, 0.012.em)
                    set(ThemeVars.radius, 10.px)
                    for (spaceVar, remVal) in spaceScale {
                        set(spaceVar, remVal.rem)
                    }
                }
            }
        }
    }

    private static var baseAndLayoutSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.base) {
                Rule(.element("body")) {
                    background(ThemeVars.bg)
                    color(ThemeVars.fg)
                    fontFamily(ThemeVars.fontSans)
                    fontSize(0.9375.rem)
                    lineHeight(.unitless(1.5))
                    fontSizeAdjust(.none)
                    fontOpticalSizing(.auto)
                    webkitFontSmoothing(.antialiased)
                    fontKerning(.normal)
                    fontSynthesis(.none)
                    textRendering(.optimizeLegibility)
                }
                Rule(.pseudoClass("focus-visible")) {
                    outline(2.px, .solid, ThemeVars.fg)
                    outlineOffset(3.px)
                    borderRadius(3.px)
                }
                Rule(.element("h1"), .element("h2"), .element("h3")) {
                    fontWeight(.medium)
                    textWrap(.balance)
                }
                Rule(
                    .compound([.element("h2"), .attr("id")]),
                    .compound([.element("h3"), .attr("id")]),
                    .compound([.element("h4"), .attr("id")]),
                    .compound([.element("section"), .attr("id")])
                ) {
                    custom("scroll-margin-top", "5rem")
                }
                Rule(.element("p")) { textWrap(.pretty) }
                Rule(.element("a")) { color(.inherit) }
                Rule(.element("nav")) {
                    display(.flex)
                    gap(ThemeVars.space3)
                    fontSize(0.8125.rem)
                    color(ThemeVars.muted)
                    Descendant(.element("a")) {
                        textDecoration(.none)
                        transition("color", 140.ms, .ease)
                        Hover { color(ThemeVars.fg) }
                        Qualifier(.attr("aria-current")) { color(ThemeVars.fg) }
                    }
                }
                Rule(.element("section") + .element("section")) { margin(.blockStart, ThemeVars.space6) }
                Rule(.element("section") > .element("h2")) {
                    fontSize(0.9375.rem)
                    fontWeight(.regular)
                    color(ThemeVars.muted)
                }
                Rule(ThemeClasses.plainList) {
                    custom("list-style-type", "\"\"")
                    padding(.zero)
                    margin(.zero)
                }
            }

            Layer(.layout) {
                Rule(ThemeClasses.page) {
                    container(name: "page", type: .inlineSize)
                    width(.min(100.pct - 2 * ThemeVars.gutter, .var(ThemeVars.measure)))
                    margin(.inline, .auto)
                    CSSRuleItem.paddingBlock(.zero, 6.rem)
                }
                Rule(ThemeClasses.ledger) {
                    display(.grid)
                    gridTemplateColumns(.length(7.5.rem), .length(1.fr))
                    gap(.column, ThemeVars.space5)
                    Container(name: "page", "width < 34rem") {
                        gridTemplateColumns(.length(1.fr))
                        gap(.row, ThemeVars.space2)
                    }
                }
            }
        }
    }

    private static var componentsSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(ThemeClasses.skip) {
                    position(.absolute)
                    inset(.inlineStart, ThemeVars.gutter)
                    inset(.blockStart, -3.rem)
                    zIndex(60)
                    background(ThemeVars.fg)
                    color(ThemeVars.bg)
                    padding(0.4.rem, 0.75.rem)
                    borderRadius(6.px)
                    textDecoration(.none)
                    fontSize(0.8125.rem)
                    Focus { inset(.blockStart, ThemeVars.space3) }
                    Media(.print) { display(.none) }
                }
                Rule(ThemeClasses.masthead) {
                    staticMasthead
                    CSSRuleItem.paddingBlock(.var(ThemeVars.space5), .var(ThemeVars.space3))
                    margin(.blockEnd, ThemeVars.space5)
                }
                Rule(ProgressiveBlur.mastheadStatic) { staticMasthead }
                Rule(ThemeClasses.brand) {
                    display(.inlineFlex)
                    alignItems(.center)
                    minHeight(1.5.rem)
                    fontWeight(.medium)
                    textDecoration(.none)
                }
                Rule(ThemeClasses.railMask) {
                    set(ThemeVars.inset, .max(.var(ThemeVars.gutter), 50.vw - ThemeVars.measure / 2))
                    set(ThemeVars.fade, .min(5.5.rem, .var(ThemeVars.inset)))
                    custom("--rail-gap", "var(--space-4)")
                    position(.relative)
                    margin(.inline, 50.pct - 50.vw)
                    overflow(.clip)
                }
                Rule(ThemeClasses.rail) {
                    scrollPadding(.inline, .var(ThemeVars.inset))
                    CSSRuleItem.paddingBlock(0.5.rem, 1.rem)
                    overflow(.x, .auto)
                    overflow(.y, .hidden)
                    CSSRuleItem.overscrollBehavior(.x, .contain)
                    scrollSnapType(.xProximity)
                    scrollbarWidth(.none)
                    maskImage(ProgressiveBlur.easedRailAlphaMask)
                    WebkitScrollbar { display(.none) }
                }
                Rule(ThemeClasses.railTrack) {
                    display(.flex)
                    gap(ThemeVars.space4)
                    Child(.element("li")) {
                        flex(0, 0, .min(19.5.rem, 84.vw))
                        scrollSnapAlign(.start)
                        display(.flex)
                    }
                }
                Rule(.class(ThemeClasses.railTrack).before, .class(ThemeClasses.railTrack).after) {
                    content(.string(""))
                    custom("flex", "0 0 calc(var(--inset) - var(--rail-gap,var(--space-4)))")
                    minHeight(1.px)
                }
                Rule(ThemeClasses.button) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(0.35.em)
                    padding(0.45.rem, 0.9.rem)
                    borderRadius(999.px)
                    border(1.px, .solid, ThemeVars.rule)
                    background(ThemeVars.surface)
                    fontSize(0.8125.rem)
                    fontWeight(.medium)
                    textDecoration(.none)
                    cursor(.pointer)
                    transition(
                        .item(property: "border-color", duration: 140.ms),
                        .item(property: "opacity", duration: 140.ms)
                    )
                    Hover { borderColor(ThemeVars.faint) }
                    Disabled { cursor(.notAllowed) }
                }
                Rule(ThemeClasses.buttonPrimary) {
                    background(ThemeVars.fg)
                    color(ThemeVars.bg)
                    borderColor(ThemeVars.fg)
                    fontWeight(.semibold)
                    Hover {
                        opacity(0.88)
                        borderColor(ThemeVars.fg)
                    }
                }
            }

            Layer(.touch) {
                Media(touchQuery) {
                    Rule(ThemeClasses.button) { minSize(.block, 44.px) }
                }
            }
        }
    }
}
