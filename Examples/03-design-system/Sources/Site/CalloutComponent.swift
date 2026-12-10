internal import Esperluette

/// Configuration passed into any `CalloutStyle` implementation.
struct CalloutConfiguration: Sendable {
    enum Tone: String, Sendable {
        case note = "Note"
        case tip = "Tip"
        case warning = "Warning"
    }

    let tone: Tone
    let title: String
    let message: String
}

/// SwiftUI-style protocol allowing consumers to supersede `Callout` markup cleanly.
protocol CalloutStyle: ComponentStyle where Configuration == CalloutConfiguration {}

/// Default bordered callout presentation using `@Component` scoped `parts` and auto-collected `@Style`.
@Component
struct DefaultCalloutView: View {
    let configuration: CalloutConfiguration

    @Style
    static var style: StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(parts.frame) {
                    padding(ThemeVars.space4)
                    border(1.px, .solid, ThemeVars.rule)
                    borderRadius(12.px)
                    margin(.block, ThemeVars.space4)
                }
                Rule(parts.tip) {
                    borderColor(ThemeVars.fg)
                }
                Rule(parts.badge) {
                    display(.inlineBlock)
                    fontSize(0.75.rem)
                    fontWeight(.semibold)
                    textTransform(.uppercase)
                    letterSpacing(0.06.em)
                    color(ThemeVars.fg)
                    margin(.blockEnd, ThemeVars.space2)
                }
                Rule(parts.title) {
                    fontWeight(.semibold)
                    margin(.blockEnd, 0.25.rem)
                }
                Rule(parts.body) {
                    color(ThemeVars.muted)
                    margin(.zero)
                }
            }
        }
    }

    var body: some View {
        aside {
            span(configuration.tone.rawValue).class(parts.badge)
            p(configuration.title).class(parts.title)
            p(configuration.message).class(parts.body)
        }
        .class(parts.frame)
        .class(when: configuration.tone == .tip, parts.tip)
        .ariaLabel(configuration.title)
    }
}

struct DefaultCalloutStyle: CalloutStyle {
    func makeBody(configuration: CalloutConfiguration) -> some View {
        DefaultCalloutView(configuration: configuration)
    }
}

/// Alternate minimal left-accented presentation injected via `@Entry` in `EnvironmentValues`.
@Component
struct MinimalCalloutView: View {
    let configuration: CalloutConfiguration

    @Style
    static var style: StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(parts.rail) {
                    padding(.inlineStart, ThemeVars.space4)
                    border(.inlineStart, 3.px, .solid, ThemeVars.fg)
                    margin(.block, ThemeVars.space4)
                }
                Rule(parts.heading) {
                    fontWeight(.semibold)
                    margin(.blockEnd, 0.25.rem)
                }
                Rule(parts.text) {
                    color(ThemeVars.muted)
                    margin(.zero)
                }
            }
        }
    }

    var body: some View {
        aside {
            p("\(configuration.tone.rawValue): \(configuration.title)").class(parts.heading)
            p(configuration.message).class(parts.text)
        }
        .class(parts.rail)
        .ariaLabel(configuration.title)
    }
}

struct MinimalCalloutStyle: CalloutStyle {
    func makeBody(configuration: CalloutConfiguration) -> some View {
        MinimalCalloutView(configuration: configuration)
    }
}

extension EnvironmentValues {
    @Entry var calloutStyle = AnyComponentStyle(DefaultCalloutStyle())
}

/// Reusable callout view that delegates rendering to the active `@Environment(\.calloutStyle)`.
struct Callout: View {
    let tone: CalloutConfiguration.Tone
    let title: String
    let message: String
    @Environment(\.calloutStyle) private var style

    var body: some View {
        style.makeBody(configuration: CalloutConfiguration(tone: tone, title: title, message: message))
    }
}
