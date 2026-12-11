internal import Esperluette

@Page("/architecture", aliases: ["/roadmap"])
struct ArchitecturePage: Page {
    private static let bodyMarkdown = """
        ## Pure-Swift `Aemi` Stack

        Esperluette is built without JavaScript toolchains, Node.js bundlers, or C++ CSS processors. Every stage compiles natively in Swift 6.4:

        | Layer | Modules | Responsibilities |
        | --- | --- | --- |
        | Core & Macros | `EsperluetteCore`, `EsperluetteMacros` | `Page`, `DynamicPage`, `RouteContext`, `DataProvider`, `SiteStore`, `@Page`, `@Component`, `@Entry` |
        | Markup & Styling | `AemiHTML`, `AemiCSS`, `AemiCSSOptimizer` | WHATWG HTML5 validation, typed CSS layers, dead-rule pruning, class compaction |
        | Content & Code | `AemiMarkdown`, `AemiFrontMatter`, `AemiLexers` | CommonMark + GFM, YAML/TOML/JSON front matter, 23-language syntax highlighting |
        | Data & Network | `AemiJSON`, `AemiHTTP` | Deterministic JSON codecs, pure-Swift `HTTPClient` & `HTTPServer`, `ETag` caching |

        ## Hybrid SSG to Dynamic & SPA Evolution

        Esperluette keeps `script-src 'none'` as the baseline while layering opt-in dynamism per route:

        ### Tier 1 · Static Shell & Fragment Navigation

        Emit sibling `AemiJSON` fragment payloads alongside full standalone HTML documents so same-origin navigation swaps `<main>` smoothly via View Transitions while preserving zero-JS fallback.

        ### Tier 2 · Compile-Time Typed `@Island` Widgets

        Attach interactive widgets to static pages with `Codable & Sendable` props serialized via `AemiJSON` (`escapeHTMLUnsafe = true`), lazy hydration triggers (`.onVisible`, `.onIdle`, `.onInteraction`), and automatic per-route CSP + SRI scoping.

        ### Tier 3 · Per-Route `RenderPolicy` & Unified `AemiHTTP` Server

        Combine `.static`, `.dynamic`, `.isr(ttlSeconds:)`, and `.spaShell` routes inside one `@main struct MySite: Site` target — sharing the exact same `Page`, `View`, `DataProvider`, and `@Store` abstractions across static CDN exports and live `AemiHTTP.HTTPServer` binaries.
        """

    var metadata: PageMetadata {
        PageMetadata(title: .metaArchTitle, description: .metaArchDescription)
    }

    var body: some View {
        let rendered = MarkdownHTMLRenderer.render(Self.bodyMarkdown)
        DocsLayout(showSidebar: true, headings: rendered.headings) {
            div(classes: .class(DocsTheme.docsPageHead)) {
                span { Text(.docsReference) }.class(DocsTheme.docsEyebrow)
                h1 { Text(.navArchitecture) }
                p { Text(.metaArchDescription) }.class(DocsTheme.docsLede)
            }
            article(classes: .class(DocsTheme.docsProse)) {
                rawHTML(rendered.html, markdownFallback: Self.bodyMarkdown)
            }
        }
    }
}
