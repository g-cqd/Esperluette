internal import Esperluette

/// Self-styled card component: its CSS is automatically collected whenever `FeatureCard` is rendered.
@Component
struct FeatureCard: View {
    let eyebrow: String
    let title: String
    let summary: String

    @Style
    static var style: StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(parts.card) {
                    display(.grid)
                    gap(0.35.rem)
                    padding(ThemeVars.space4)
                    border(1.px, .solid, ThemeVars.rule)
                    borderRadius(12.px)
                    width(100.pct)
                }
                Rule(parts.eyebrow) {
                    fontSize(0.75.rem)
                    textTransform(.uppercase)
                    letterSpacing(0.05.em)
                    color(ThemeVars.muted)
                }
                Rule(parts.heading) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(0.4.rem)
                    fontWeight(.semibold)
                }
                Rule(parts.summary) {
                    fontSize(0.9375.rem)
                    color(ThemeVars.muted)
                    margin(.zero)
                }
            }
        }
    }

    var body: some View {
        article {
            span(eyebrow).class(parts.eyebrow)
            span {
                Self.sparkIcon
                title
            }
            .class(parts.heading)
            p(summary).class(parts.summary)
        }
        .class(parts.card)
    }

    private static var sparkIcon: SVGNode {
        SVGNode.svg(viewBox: SVGViewBox(width: 16, height: 16), ariaHidden: true) {
            SVGNode.path(d: "M8 2l1.8 4.2L14 8l-4.2 1.8L8 14l-1.8-4.2L2 8l4.2-1.8Z", fill: "currentColor")
        }
    }
}
