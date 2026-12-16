internal import Esperluette

@Page("/markup-showcase")
struct MarkupShowcasePage: Page {
    @Environment(\.route) var route
    @Environment(\.rootDirectory) var assetsRoot

    private static let tocHeadings: [MarkdownHeading] = [
        MarkdownHeading(level: 2, title: "Tables & Zero-JS Layout Switcher", id: "tables"),
        MarkdownHeading(level: 2, title: "Table Spans, Footer & Manual Tags", id: "table-spans"),
        MarkdownHeading(level: 2, title: "DisclosureGroup (Accordion & Rich Label)", id: "disclosure"),
        MarkdownHeading(level: 2, title: "ScrollView & Overflow Controls", id: "overflow"),
        MarkdownHeading(level: 2, title: "LabeledList & LabeledContent", id: "labeled-list"),
        MarkdownHeading(level: 2, title: "GroupBox, Picker, ProgressView & Gauge", id: "controls"),
        MarkdownHeading(level: 2, title: "Figure, HeadingGroup & RubyAnnotation", id: "editorial"),
        MarkdownHeading(level: 2, title: "Inline & Fenced Code Blocks", id: "code")
    ]

    var metadata: PageMetadata {
        PageMetadata(
            title: "Markup & Components Showcase · Esperluette",
            description:
                "Live code-and-rendering showcase of every EsperluetteHTML structural component, table overflow mode, zero-JS layout switcher, and typography style."
        )
    }

    var body: some View {
        DocsLayout(showSidebar: true, headings: Self.tocHeadings) {
            div(classes: .class(DocsTheme.docsPageHead)) {
                span("Reference · Live Rendered Specimens", classes: .class(DocsTheme.docsEyebrow))
                h1("Markup & Components Showcase")
                p(
                    "Every SwiftUI-aligned EsperluetteHTML component alongside its exact Swift source code — rendered live with zero JavaScript."
                )
                .class(DocsTheme.docsLede)
            }

            tablesSection
            spansSection
            disclosureSection
            overflowSection
            labeledListSection
            controlsSection
            editorialSection
            codeSection
        }
    }

    func specimen(
        title: String,
        code swiftSource: String,
        @HTMLFlowBuilder preview: () -> [HTMLTreeEntry]
    ) -> HTMLFlow {
        let fenced = "```swift\n\(swiftSource)\n```"
        let highlighted = MarkdownHTMLRenderer.render(
            fenced,
            siteHost: route.siteHost,
            assetsRoot: assetsRoot
        )
        return HTMLFlow {
            div(classes: .class(DocsTheme.docsSection)) {
                h3(title)
                div(classes: .class(DocsTheme.docsProse)) {
                    rawHTML(highlighted.html, markdownFallback: fenced)
                }
                div(classes: [StructuralClasses.contain]) {
                    HTMLFlow(preview())
                }
            }
        }
    }
}
