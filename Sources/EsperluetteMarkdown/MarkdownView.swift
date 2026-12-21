public import EsperluetteCore
public import EsperluetteHTML

/// Declarative SwiftUI-like view that renders Markdown source through `AemiMarkdown` + `AemiLexers`
/// while respecting the enclosing `@Environment` route host and external link policy.
public struct MarkdownView: View {
    @Environment(\.route) private var route
    @Environment(\.externalLinkPolicy) private var externalLinkPolicy

    public let source: String
    public let classes: ClassList
    public let allowRawHTML: Bool

    public init(_ source: String, classes: ClassList = "prose", allowRawHTML: Bool = false) {
        self.source = source
        self.classes = classes
        self.allowRawHTML = allowRawHTML
    }

    public var body: some View {
        let rendered = MarkdownHTMLRenderer.render(
            source,
            siteHost: route.siteHost,
            openExternalInNewTab: externalLinkPolicy.openInNewTab,
            allowRawHTML: allowRawHTML
        )
        div(classes: classes) {
            rawHTML(rendered.html, markdownFallback: source)
        }
    }
}
