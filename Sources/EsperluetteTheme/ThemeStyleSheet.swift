public import AemiCSS

/// Typed `AemiCSS.StyleSheet` implementing the unified Swiss Ledger / Shelf theme
/// (zero raw CSS strings) matching the exact pre-v2 typography, palette, spacing,
/// cosine-eased 9-stop rail mask, and SwiftUI-style `CSSEdge` / `CSSAxis` modifiers.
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

    private static var touchQuery: CSSMediaQuery {
        .pointerCoarse || .maxWidth(.rem(40))
    }

    private static var staticMasthead: CSSRuleItem {
        CSSRuleItem.position(.static)
            .margin(.inline, .zero)
            .padding(.inline, .zero)
            .border(.blockEnd, .px(1), .solid, .var(ThemeVars.rule))
    }

    public static var base: AemiCSS.StyleSheet {
        AemiCSS.StyleSheet {
            .layerOrder(.reset, .tokens, .base, .layout, .components, .overrides, .touch, .print)

                .fontFace(family: "SF Pro Web", url: "/assets/fonts/SFPro.woff2", weight: .range(1, 1000))
                .fontFace(
                    family: "SF Pro Web",
                    url: "/assets/fonts/SFPro-Italic.woff2",
                    weight: .range(1, 1000),
                    style: .italic
                )
                .fontFace(family: "SF Mono Web", url: "/assets/fonts/SFMono.woff2", weight: .range(1, 1000))
                .fontFace(
                    family: "SF Mono Web",
                    url: "/assets/fonts/SFMono-Italic.woff2",
                    weight: .range(1, 1000),
                    style: .italic
                )
                .fontFace(family: "Inter Web", url: "/assets/fonts/InterVariable.woff2", weight: .range(100, 900))
                .fontFace(
                    family: "Inter Web",
                    url: "/assets/fonts/InterVariable-Italic.woff2",
                    weight: .range(100, 900),
                    style: .italic
                )

                .layer(.reset) {
                    .rule(.universal, .universal.before, .universal.after) { .boxSizing(.borderBox) }
                        .rule(.element("html")) { .overflow(.x, .clip) }
                        .rule(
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
                        ) { .margin(.zero) }
                        .rule(.element("img"), .element("svg")) { .display(.block).maxWidth(.percent(100)) }
                }

                .layer(.tokens) {
                    .rule(.root) {
                        CSSRuleItem.colorScheme(.lightDark)
                        for (token, light, dark) in palette {
                            CSSRuleItem.set(token, .lightDark(.validatedHex(light), .validatedHex(dark)))
                        }
                        CSSRuleItem.set(ThemeVars.fontSans, fontStacks.sans)
                            .set(ThemeVars.fontDisplay, fontStacks.display)
                            .set(ThemeVars.fontMono, fontStacks.mono)
                            .set(ThemeVars.measure, .rem(44))
                            .set(ThemeVars.gutter, .max(.rem(1.25), .env("safe-area-inset-left")))
                            .set(ThemeVars.trackSmall, .em(0.012))
                            .set(ThemeVars.radius, .px(10))
                        for (spaceVar, remVal) in spaceScale {
                            CSSRuleItem.set(spaceVar, .rem(remVal))
                        }
                    }
                }

                .layer(.base) {
                    .rule(.element("body")) {
                        .background(.var(ThemeVars.bg))
                            .color(.var(ThemeVars.fg))
                            .fontFamily(.var(ThemeVars.fontSans))
                            .fontSize(.rem(0.9375))
                            .lineHeight(.unitless(1.5))
                            .fontSizeAdjust(.none)
                            .fontOpticalSizing(.auto)
                            .webkitFontSmoothing(.antialiased)
                            .fontKerning(.normal)
                            .fontSynthesis(.none)
                            .textRendering(.optimizeLegibility)
                    }
                    .rule(.pseudoClass("focus-visible")) {
                        .outline(.px(2), .solid, .var(ThemeVars.fg))
                            .outlineOffset(.px(3))
                            .borderRadius(.px(3))
                    }
                    .rule(.element("h1"), .element("h2"), .element("h3")) { .fontWeight(.medium).textWrap(.balance) }
                    .rule(.compound([.element("h2"), .attr("id")]), .compound([.element("section"), .attr("id")])) {
                        .custom("scroll-margin-top", "4.5rem")
                    }
                    .rule(.element("p")) { .textWrap(.pretty) }
                    .rule(.element("a")) { .color(.inherit) }
                    .rule(.element("nav")) {
                        .display(.flex)
                            .gap(.var(ThemeVars.space3))
                            .fontSize(.rem(0.8125))
                            .color(.var(ThemeVars.muted))
                            .descendant(.element("a")) {
                                .textDecoration(.none)
                                    .transition("color", .ms(140), .ease)
                                    .hover { .color(.var(ThemeVars.fg)) }
                                    .qualifier(.attr("aria-current")) { .color(.var(ThemeVars.fg)) }
                            }
                    }
                    .rule(.element("section") + .element("section")) { .margin(.blockStart, .var(ThemeVars.space6)) }
                    .rule(.element("section") > .element("h2")) {
                        .fontSize(.rem(0.9375))
                            .fontWeight(.regular)
                            .color(.var(ThemeVars.muted))
                    }
                    .rule(.compound([.element("ul"), .attr("role", equals: "list")])) {
                        .listStyleNone().padding(.zero).margin(.zero)
                    }
                }

                .layer(.layout) {
                    .rule(.class(ThemeClasses.page)) {
                        .container(name: "page", type: .inlineSize)
                            .width(.min(.calc(.percent(100) - 2 * .var(ThemeVars.gutter)), .var(ThemeVars.measure)))
                            .margin(.inline, .auto)
                            .paddingBlock(.zero, .rem(6))
                    }
                    .rule(.class(ThemeClasses.ledger)) {
                        .display(.grid)
                            .gridTemplateColumns(.length(.rem(7.5)), .length(.fr(1)))
                            .gap(.column, .var(ThemeVars.space5))
                            .container(name: "page", "width < 34rem") {
                                .gridTemplateColumns(.length(.fr(1)))
                                    .gap(.row, .var(ThemeVars.space2))
                            }
                    }
                }

                .layer(.components) {
                    .rule(.class(ThemeClasses.skip)) {
                        .position(.absolute)
                            .inset(.inlineStart, .var(ThemeVars.gutter))
                            .inset(.blockStart, .rem(-3))
                            .zIndex(60)
                            .background(.var(ThemeVars.fg))
                            .color(.var(ThemeVars.bg))
                            .padding(.rem(0.4), .rem(0.75))
                            .borderRadius(.px(6))
                            .textDecoration(.none)
                            .fontSize(.rem(0.8125))
                            .focus { .inset(.blockStart, .var(ThemeVars.space3)) }
                            .media(.print) { .display(.none) }
                    }
                    .rule(.class(ThemeClasses.masthead)) {
                        .position(.sticky)
                            .inset(.blockStart, .px(0))
                            .zIndex(40)
                            .margin(.inline, .calc(.percent(50) - .vw(50)))
                            .padding(
                                .inline,
                                .max(.var(ThemeVars.gutter), .calc(.vw(50) - .var(ThemeVars.measure) / 2))
                            )
                            .paddingBlock(.var(ThemeVars.space5), .var(ThemeVars.space3))
                            .margin(.blockEnd, .var(ThemeVars.space5))
                            .media(.print) { staticMasthead }
                    }
                    .rule(.class(ProgressiveBlur.mastheadStatic)) { staticMasthead }
                    .rule(.class(ThemeClasses.brand)) { .fontWeight(.medium).textDecoration(.none) }
                    .rule(.class(ThemeClasses.railMask)) {
                        .set(
                            ThemeVars.inset,
                            .max(.var(ThemeVars.gutter), .calc(.vw(50) - .var(ThemeVars.measure) / 2))
                        )
                        .set(ThemeVars.fade, .min(.rem(5.5), .var(ThemeVars.inset)))
                        .position(.relative)
                        .margin(.inline, .calc(.percent(50) - .vw(50)))
                        .overflow(.clip)
                    }
                    .rule(.class(ThemeClasses.rail)) {
                        .scrollPadding(.inline, .var(ThemeVars.inset))
                            .paddingBlock(.rem(0.5), .rem(1))
                            .overflow(.x, .auto)
                            .overflow(.y, .hidden)
                            .overscrollBehavior(.x, .contain)
                            .scrollSnapType(.xProximity)
                            .scrollbarWidth(.none)
                            .maskImage(ProgressiveBlur.easedRailAlphaMask)
                            .custom("-webkit-mask-image", ProgressiveBlur.easedRailAlphaMask.cssText)
                            .webkitScrollbar { .display(.none) }
                    }
                    .rule(.class(ThemeClasses.railTrack).before, .class(ThemeClasses.railTrack).after) {
                        .content(.string(""))
                            .flex(0, 0, .calc(.var(ThemeVars.inset) - .var(ThemeVars.space4)))
                    }
                    .rule(.class(ThemeClasses.button)) {
                        .display(.inlineFlex)
                            .alignItems(.center)
                            .gap(.em(0.35))
                            .padding(.rem(0.45), .rem(0.9))
                            .borderRadius(.px(999))
                            .border(.px(1), .solid, .var(ThemeVars.rule))
                            .background(.var(ThemeVars.surface))
                            .fontSize(.rem(0.8125))
                            .fontWeight(.medium)
                            .textDecoration(.none)
                            .transition(
                                .item(property: "border-color", duration: .ms(140)),
                                .item(property: "opacity", duration: .ms(140))
                            )
                            .hover { .borderColor(.var(ThemeVars.faint)) }
                    }
                    .rule(.class(ThemeClasses.buttonPrimary)) {
                        .background(.var(ThemeVars.fg))
                            .color(.var(ThemeVars.bg))
                            .borderColor(.var(ThemeVars.fg))
                            .fontWeight(.semibold)
                            .hover { .opacity(0.88).borderColor(.var(ThemeVars.fg)) }
                    }
                }

                .layer(.touch) {
                    .media(touchQuery) {
                        .rule(.class(ThemeClasses.button)) { .minSize(.block, .px(44)) }
                    }
                }
        }
            + ProgressiveBlur.styleSheet
            + hoverPills
    }
}
