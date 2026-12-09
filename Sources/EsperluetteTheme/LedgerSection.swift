public import EsperluetteCore
internal import EsperluetteHTML

/// Two-column Swiss ledger section (`7.5rem` left heading + right content, collapsing on mobile).
public struct LedgerSection<Content: View>: View {
    public let id: String
    public let title: String
    public let content: Content

    public init(id: String, title: String, @ViewBuilder content: () -> Content) {
        self.id = id
        self.title = title
        self.content = content()
    }

    public var body: some View {
        Element("section", classes: [ThemeTokens.ledger]) {
            Heading(2, title, id: id)
            Element("div") { content }
        }
        .aria("labelledby", id)
    }
}
