public import EsperluetteCore
internal import EsperluetteHTML

/// Unified single-column shell shared across pages (`--measure: 44rem` + masthead hairline + skip link).
public struct PageShell<Header: View, Content: View>: ScopedView {
    public let header: Header
    public let content: Content

    public init(@ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.header = header()
        self.content = content()
    }

    public func body(in scope: RenderScope) -> some View {
        let skipLabel = scope.route.locale.languageCode == "fr" ? "Aller au contenu" : "Skip to content"
        return Element("div", classes: [ThemeTokens.page]) {
            Link(skipLabel, href: "#main", classes: [ThemeTokens.skip])
            Element("header", classes: [ThemeTokens.masthead]) { header }
            Element("main") { content }.id("main")
        }
    }
}
