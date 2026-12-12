public import AemiCSS

extension ThemeStyleSheet {
    public enum HoverLinkKind: Sendable {
        /// Tight word/phrase `::after` squircle pill (`inset: -4px -7px`, `scale(0.92 → 1)`), NO underline.
        case squirclePill
        /// W1 `box-decoration-break: clone` per-line pill whose quiet resting underline dissolves on hover.
        case prosePill
    }

    private static var fineHoverQuery: CSSMediaQuery { .raw("(hover:hover) and (pointer:fine)") }
    private static var reducedTransparencyQuery: CSSMediaQuery { .raw("(prefers-reduced-transparency:reduce)") }
    private static var reducedMotionQuery: CSSMediaQuery { .raw("(prefers-reduced-motion:reduce)") }

    /// Chrome hover pills (`.masthead a:not(.btn)`, `footer a:not(.es-locale-opt)`), gated to fine hover pointers
    /// and honoring `prefers-reduced-transparency: reduce` and `prefers-reduced-motion: reduce`.
    public static var hoverPills: AemiCSS.StyleSheet {
        let mastheadLink =
            CSSSelector.class(ThemeClasses.masthead)
            >> .compound([.element("a"), .not(.class(ThemeClasses.button))])
        let footerLink =
            CSSSelector.element("footer")
            >> .compound([.element("a"), .not(.class(LocaleNavigationClasses.esLocaleOpt))])
        return hoverLinkRules(
            for: [mastheadLink, footerLink],
            kind: .squirclePill,
            in: .components
        )
    }

    public static func squirclePillRules(
        for selectors: [CSSSelector],
        in layer: CSSLayer = .overrides
    ) -> AemiCSS.StyleSheet {
        hoverLinkRules(for: selectors, kind: .squirclePill, in: layer)
    }

    public static func prosePillRules(
        for selectors: [CSSSelector],
        in layer: CSSLayer = .overrides
    ) -> AemiCSS.StyleSheet {
        hoverLinkRules(for: selectors, kind: .prosePill, in: layer)
    }

    public static func hoverLinkRules(
        for selectors: [CSSSelector],
        kind: HoverLinkKind,
        in layer: CSSLayer = .overrides
    ) -> AemiCSS.StyleSheet {
        guard !selectors.isEmpty else { return StyleSheet {} }
        let baseSel = CSSSelector.list(selectors)
        let afterSel = CSSSelector.list(selectors.map(\.after))
        let hoverSel = CSSSelector.list(selectors.map(\.hover))
        let hoverAfterSel = CSSSelector.list(selectors.map { $0.hover.after })

        let primary =
            kind == .squirclePill
            ? squirclePillSheet(base: baseSel, after: afterSel, hoverAfter: hoverAfterSel, layer: layer)
            : prosePillSheet(base: baseSel, hover: hoverSel, layer: layer)
        let rtTarget = kind == .squirclePill ? afterSel : hoverSel
        let rmTarget = kind == .squirclePill ? afterSel : baseSel
        return primary
            + StyleSheet {
                .layer(layer) {
                    .media(reducedTransparencyQuery) {
                        .media(fineHoverQuery) {
                            .rule(rtTarget) { .background(.var(ThemeVars.surface2)) }
                        }
                    }
                    .media(reducedMotionQuery) {
                        .rule(rmTarget) {
                            if kind == .squirclePill {
                                .custom("transition", "none").custom("transform", "none")
                            } else {
                                .custom("transition", "none")
                            }
                        }
                    }
                }
            }
    }

    private static func squirclePillSheet(
        base: CSSSelector,
        after: CSSSelector,
        hoverAfter: CSSSelector,
        layer: CSSLayer
    ) -> AemiCSS.StyleSheet {
        StyleSheet {
            .layer(layer) {
                .rule(base) { .position(.relative).zIndex(0).textDecoration(.none) }
                    .media(fineHoverQuery) {
                        .rule(after) {
                            .content(.string(""))
                                .position(.absolute)
                                .inset(.block, .px(-4))
                                .inset(.inline, .px(-7))
                                .zIndex(-1)
                                .borderRadius(.px(8))
                                .custom("background", "color-mix(in oklab,var(--fg) 8.5%,transparent)")
                                .opacity(0)
                                .custom("transform", "scale(.92)")
                                .custom("transition", "transform 160ms cubic-bezier(.22,1,.36,1),opacity 150ms ease")
                                .pointerEvents(.none)
                                .supports(.supportsCornerShape(.squircle)) {
                                    .cornerShape(.squircle).borderRadius(.px(11))
                                }
                        }
                        .rule(hoverAfter) { .opacity(1).custom("transform", "scale(1)") }
                    }
            }
        }
    }

    private static func prosePillSheet(
        base: CSSSelector,
        hover: CSSSelector,
        layer: CSSLayer
    ) -> AemiCSS.StyleSheet {
        StyleSheet {
            .layer(layer) {
                .rule(base) {
                    .textDecoration(.underline)
                        .custom("text-decoration-color", "color-mix(in oklab,var(--fg) 26%,transparent)")
                        .custom("text-underline-offset", "0.22em")
                        .custom(
                            "transition",
                            "background-color 150ms ease,text-decoration-color 150ms ease,color 140ms ease"
                        )
                }
                .media(fineHoverQuery) {
                    .rule(base) {
                        .padding(.px(3), .px(6.5))
                            .margin(.px(-3), .px(-6.5))
                            .borderRadius(.px(8))
                            .custom("-webkit-box-decoration-break", "clone")
                            .custom("box-decoration-break", "clone")
                            .supports(.supportsCornerShape(.squircle)) {
                                .cornerShape(.squircle).borderRadius(.px(10))
                            }
                    }
                    .rule(hover) {
                        .custom("background-color", "color-mix(in oklab,var(--fg) 8.5%,transparent)")
                            .custom("text-decoration-color", "transparent")
                    }
                }
            }
        }
    }

    public static var squircleRowHighlight: CSSRuleItem {
        CSSRuleItem.media(fineHoverQuery) {
            .borderRadius(.px(10))
                .transition("background-color", .ms(150), .ease)
                .supports(.supportsCornerShape(.squircle)) {
                    .cornerShape(.squircle).borderRadius(.px(13))
                }
                .hover {
                    .custom("background-color", "color-mix(in oklab,var(--fg) 6.5%,transparent)")
                }
                .media(reducedTransparencyQuery) {
                    .hover { .background(.var(ThemeVars.surface2)) }
                }
                .media(reducedMotionQuery) { .custom("transition", "none") }
        }
    }
}
