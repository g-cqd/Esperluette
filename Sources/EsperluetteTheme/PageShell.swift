public import EsperluetteCore
internal import EsperluetteHTML

/// Unified single-column shell shared across pages (`--measure: 44rem` + masthead hairline).
public struct PageShell<Header: View, Content: View>: View {
    public let header: Header
    public let content: Content

    public init(@ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.header = header()
        self.content = content()
    }

    public var body: some View {
        Element("div", classes: [ThemeTokens.page]) {
            Element("header", classes: [ThemeTokens.masthead]) { header }
            Element("main") { content }.id("main")
        }
    }
}
