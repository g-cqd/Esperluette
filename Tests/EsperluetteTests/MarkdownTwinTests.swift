import Esperluette
import Foundation
import Testing

@Suite("Markdown twin")
struct MarkdownTwinTests {
    private struct SamplePage: Page {
        static let routePath = "/sample"
        var metadata: PageMetadata { PageMetadata(title: "Sample · Site", description: "A sample page.") }
        var body: some View {
            HTMLFlow.div {
                HTMLFlow.a(href: "#main") { "Skip to content" }.data("markdown", "skip")
                HTMLFlow.header {
                    HTMLFlow.a(href: "/") { "Site" }
                    HTMLFlow.nav {
                        HTMLFlow.a(href: "/cv") { "CV" }
                        HTMLFlow.a(href: "/archive") { "Archive" }
                    }
                }
                HTMLFlow.main(id: "main") {
                    HTMLFlow.h1 { "Site" }
                    HTMLFlow.p {
                        "Hello "
                        HTMLPhrasing.strong { "bold" }
                        " and "
                        HTMLPhrasing.em { "slanted" }
                        "."
                    }
                    HTMLFlow.section {
                        HTMLFlow.h2 { "Work" }
                        HTMLFlow.ul {
                            HTMLListItems.li {
                                HTMLFlow.a(href: "https://example.org/a") { "Alpha" }
                                HTMLFlow.span { "first" }
                                HTMLFlow.span { "2024" }
                            }
                            HTMLListItems.li {
                                HTMLFlow.a(href: "/b") { "Beta" }
                                HTMLFlow.span { "second" }
                            }
                        }
                    }
                    HTMLFlow.a(href: "/icon") { "" }
                    HTMLFlow.p { "5 * 3 [x] | y" }
                }
            }
        }
    }

    private func render() -> RenderedPage {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/sample")
        let scope = RenderScope(environment: EnvironmentValues(), route: route, mode: .release)
        return PageRenderer.render(SamplePage(), scope: scope, baseStyles: [], cssDelivery: .inline)
    }

    @Test("headings, emphasis, lists and links become CommonMark")
    func structure() {
        let md = render().markdown
        #expect(md.hasPrefix("# Sample · Site\n\n> A sample page.\n\n"))
        #expect(md.contains("[Site](https://example.org/)"))
        #expect(md.contains("[CV](https://example.org/cv) [Archive](https://example.org/archive)"))
        #expect(md.contains("Hello **bold** and *slanted*."))
        #expect(md.contains("## Work"))
        #expect(md.contains("- [Alpha](https://example.org/a) first 2024"))
        #expect(md.contains("- [Beta](https://example.org/b) second"))
    }

    @Test("the body h1 equal to the title is dropped, skipped nodes and empty links vanish")
    func noise() {
        let md = render().markdown
        #expect(!md.contains("Skip to content"))
        #expect(!md.contains("[](https://example.org/icon)"))
        #expect(md.components(separatedBy: "\n# ").count == 1)
        #expect(!md.contains("\n\n\n"))
    }

    @Test("markdown metacharacters in text are escaped")
    func escaping() {
        #expect(render().markdown.contains(#"5 \* 3 \[x\] | y"#))
    }
}
