import AemiCSS
import Esperluette
import Foundation
import Testing

@Component
private struct V3FeatureBadge: View {
    let label: String

    @Style
    static var style: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(scopedClass) {
                    display(.inlineFlex)
                    alignItems(.center)
                    padding(2.px, 8.px)
                    borderRadius(999.px)
                    gap(4.px)
                    animation("v3-fade 140ms ease")
                }
                Rule(part("dot")) {
                    width(7.px)
                    height(7.px)
                    borderRadius(999.px)
                }
            }
        }
    }

    var body: some View {
        span {
            span {}.class(Self.part("dot")).ariaHidden()
            label
        }
        .class(Self.scopedClass)
    }
}

@Component
private struct V3UnusedComponent: View {
    @Style
    static var style: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(scopedClass) {
                    opacity(0.42)
                }
            }
        }
    }

    var body: some View {
        div { "never rendered" }.class(Self.scopedClass)
    }
}

private struct V3DemoPage: Page {
    static let routePath = "/"
    let items = ["Swift", "AemiCSS", "Esperluette"]

    var metadata: PageMetadata {
        PageMetadata(title: "v3 DSL Demo", description: "Testing Esperluette v3 DSL")
    }

    var body: some View {
        main {
            h1 { "v3 DSL Demo" }.id("title")
            p {
                "Built with "
                a(href: "https://example.com") {
                    strong { "Esperluette" }
                    " v3"
                }
                .ariaLabel("Esperluette v3 website")
            }
            ul {
                for item in items {
                    li {
                        V3FeatureBadge(label: item)
                    }
                }
            }
            .role(.list)
        }
    }
}

@Suite("Esperluette v3 · Short WHATWG Tags, Modifiers, @Component/@Style & AemiCSS v3")
struct V3DSLTests {
    @Test(
        "Short lowercase HTML5 tags, native for-in loops, modifiers, and auto-collected @Component/@Style work end-to-end"
    )
    func v3ComponentAndShortTagsReleaseBuild() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-v3-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let baseSheet = StyleSheet {
            LayerOrder(.reset, .components, .overrides)
            Keyframes("v3-fade") {
                From { opacity(1) }
                To { opacity(0) }
            }
            Layer(.reset) {
                Rule(.element("main")) {
                    padding(1.rem, 1.5.rem)
                    margin(.inline, -0.5.rem)
                }
            }
        }

        let route = RouteContext(
            siteHost: "v3.example",
            siteBaseURL: "https://v3.example",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/"]
        )
        let config = SiteBuildConfig(
            title: "v3 Demo",
            summary: "v3 DSL test",
            siteHost: "v3.example",
            siteBaseURL: "https://v3.example",
            mode: .release,
            hosting: .cloudflarePages,
            styleSheet: baseSheet,
            agentDiscovery: AgentDiscoveryConfig { $0.enabled = false }
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(V3DemoPage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)

        let html = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(html.contains("<h1 id=\"title\">v3 DSL Demo</h1>"))
        #expect(html.contains("aria-label=\"Esperluette v3 website\""))
        #expect(html.contains("role=\"list\""))
        #expect(html.contains("Swift"))
        #expect(html.contains("AemiCSS"))
        #expect(html.contains("Esperluette"))
        // Scoped component CSS auto-collected and compacted in release (raw name gone, style rules present!)
        #expect(!html.contains("es-cmp-v3-feature-badge"))
        #expect(html.contains("border-radius:999px"))
        #expect(html.contains("@keyframes v3-fade"))
        // Unrendered component's CSS was never collected!
        #expect(!html.contains("opacity:.42"))
    }
}
