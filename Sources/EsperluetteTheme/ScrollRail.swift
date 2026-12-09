public import EsperluetteCore
internal import EsperluetteHTML

/// Horizontal bleeding scroll rail with cosine-eased alpha edge mask and flush first/last alignment.
public struct ScrollRail<Content: View>: View {
    public let label: String
    public let content: Content

    public init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        Element("div", classes: [ThemeTokens.railMask]) {
            Element("div", classes: [ThemeTokens.rail]) {
                Element("div", classes: [ThemeTokens.railStrip]) {
                    Element("ul", attributes: [("role", "list")], classes: [ThemeTokens.railTrack]) {
                        content
                    }
                }
            }
            .role("region")
            .aria("label", label)
            .attribute("tabindex", "0")
        }
    }
}
