public import EsperluetteCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Declarative SwiftUI-like view that renders Markdown source through `AemiMarkdown` + `AemiLexers`
/// while respecting the enclosing ``RenderScope``'s external link policy.
public struct MarkdownView: ScopedView {
    public let source: String
    public let classes: [StyleToken]

    public init(_ source: String, classes: [StyleToken] = [StyleToken("prose")]) {
        self.source = source
        self.classes = classes
    }

    public func body(in scope: RenderScope) -> Element<RawHTML> {
        let rendered = MarkdownHTMLRenderer.render(
            source,
            siteHost: scope.route.siteHost,
            openExternalInNewTab: scope.environment.externalLinkPolicy.openInNewTab
        )
        return Element("div", classes: classes) {
            RawHTML(rendered.html, markdownFallback: source)
        }
    }
}
