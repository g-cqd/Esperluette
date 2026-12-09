public import AemiCSS

extension ThemeStyleSheet {
    /// Hybrid squircle + W1 `box-decoration-break: clone` hover pills gated to fine hover pointers:
    /// - Chrome links (`.masthead a`, `footer a`): `scale(0.92 → 1)` squircle `::after` ink pill
    /// - Inline prose links (`main p a`): per-line `box-decoration-break: clone` soft ink pill whose
    ///   quiet resting underline dissolves smoothly on hover
    public static var hoverPills: AemiCSS.StyleSheet {
        let mastheadLinks = CSSSelector.class(ThemeClasses.masthead) >> .element("a")
        let footerLinks = CSSSelector.element("footer") >> .element("a")
        let proseLinks = (CSSSelector.element("main") >> .element("p")) >> .element("a")

        return StyleSheet {
            .layer(.components) {
                .rule(mastheadLinks, footerLinks) {
                    .position(.relative).zIndex(0)
                }
                .rule(mastheadLinks.after, footerLinks.after) {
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
                            .custom("corner-shape", "superellipse(1.65)").borderRadius(.px(11))
                        }
                }
                .rule(proseLinks) {
                    .padding(.em(0.08), .em(0.28))
                        .margin(.em(-0.08), .em(-0.28))
                        .borderRadius(.px(6))
                        .custom("-webkit-box-decoration-break", "clone")
                        .custom("box-decoration-break", "clone")
                        .custom("text-decoration-color", "color-mix(in oklab,var(--fg) 26%,transparent)")
                        .custom("text-underline-offset", "0.22em")
                        .custom(
                            "transition",
                            "background-color 150ms ease,text-decoration-color 150ms ease,color 140ms ease"
                        )
                }
                .media(.raw("(hover:hover)")) {
                    .rule(mastheadLinks.hover.after, footerLinks.hover.after) {
                        .opacity(1).custom("transform", "scale(1)")
                    }
                    .rule(proseLinks.hover) {
                        .custom("background-color", "color-mix(in oklab,var(--fg) 9%,transparent)")
                            .custom("text-decoration-color", "transparent")
                    }
                }
            }
        }
    }
}
