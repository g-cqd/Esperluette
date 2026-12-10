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

extension EnvironmentValues {
    @Entry fileprivate var greetingPrefix: String = "Hello"
}

private struct EnvGreetingView: View {
    @Environment(\.route) private var route
    @Environment(\.localeIdentifier) private var locale
    @Environment(\.greetingPrefix) private var prefix

    var body: some View {
        p {
            "\(prefix) [\(locale.code)] → \(route.href(EnvMetadataPage.self)) (active=\(route.isActive(EnvMetadataPage.self)))"
        }
    }
}

@Page("/projects")
private struct EnvProjectsPage {
    var metadata: PageMetadata { PageMetadata(title: "Projects", description: "Projects.") }
    var body: some View { main { h1("Projects") } }
}

@Page("/about")
private struct EnvMetadataPage {
    @Environment(\.localeIdentifier) private var locale
    @Environment(\.route) private var route

    var metadata: PageMetadata {
        PageMetadata(title: "Title-\(locale.code)", description: "Alt-\(route.alternatePath ?? "none")")
    }

    var body: some View {
        main {
            h1 { "Page \(locale.code)" }
            EnvGreetingView()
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

    @Test("@Environment, @Entry, and RouteContext helpers work across concurrent TaskGroup renders")
    func environmentEntryAndRouteHelpers() async throws {
        let alts: [LocaleIdentifier: String] = [.english: "/about", .french: "/fr/about"]
        let enRoute = RouteContext(
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            path: "/about",
            locale: .english,
            defaultLocale: .english,
            alternateLocales: alts
        )
        let frRoute = RouteContext(
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            path: "/fr/about",
            locale: .french,
            defaultLocale: .english,
            alternateLocales: alts
        )

        #expect(enRoute.isDefaultLocale)
        #expect(!frRoute.isDefaultLocale)
        #expect(enRoute.homeHref == "/")
        #expect(frRoute.homeHref == "/fr/")
        #expect(enRoute.href(EnvProjectsPage.self) == "/projects")
        #expect(frRoute.href(EnvProjectsPage.self) == "/fr/projects")
        #expect(frRoute.isActive(EnvMetadataPage.self))
        #expect(frRoute.isInSubtree(of: EnvMetadataPage.self))
        #expect(!frRoute.isActive(EnvProjectsPage.self))
        #expect(enRoute.alternatePath == "/fr/about")
        #expect(frRoute.alternatePath == "/about")

        // Render EN and FR concurrently in a TaskGroup to verify @TaskLocal isolation.
        let results = await withTaskGroup(of: (String, String).self) { group in
            for (tag, route, prefix) in [("en", enRoute, "Hi"), ("fr", frRoute, "Salut")] {
                group.addTask {
                    var env = EnvironmentValues()
                    env.greetingPrefix = prefix
                    let scope = RenderScope(environment: env, route: route, mode: .debug)
                    let rendered = PageRenderer.render(EnvMetadataPage(), scope: scope)
                    return (tag, rendered.html)
                }
            }
            var out: [String: String] = [:]
            for await (k, v) in group { out[k] = v }
            return out
        }

        let enHTML = try #require(results["en"])
        let frHTML = try #require(results["fr"])
        #expect(enHTML.contains("<title>Title-en</title>"))
        #expect(enHTML.contains("Alt-/fr/about"))
        #expect(enHTML.contains("Hi [en] → /about (active=true)"))
        #expect(frHTML.contains("<title>Title-fr</title>"))
        #expect(frHTML.contains("Alt-/about"))
        #expect(frHTML.contains("Salut [fr] → /fr/about (active=true)"))
    }
}
