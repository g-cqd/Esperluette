internal import Esperluette

@Page("/architecture", aliases: ["/roadmap"])
struct ArchitecturePage: Page {
    private static let bodyMarkdown = """
        ## Pure-Swift `Aemi` Stack

        Esperluette is built without JavaScript toolchains, Node.js bundlers, or C++ CSS processors. Every stage compiles natively in Swift 6.4:

        | Layer | Modules | Responsibilities |
        | --- | --- | --- |
        | Core & Macros | `EsperluetteCore`, `EsperluetteMacros` | `Page`, `DynamicPage`, `RouteContext`, `DataProvider`, `SiteStore`, `@Page`, `@Component`, `@Entry`, `PreferenceKey` |
        | Markup & Styling | `EsperluetteHTML`, `AemiHTML`, `AemiCSS`, `AemiCSSOptimizer` | WHATWG HTML5 content models, interactive elements (`canvas`, `template`, `fieldLabel`), typed CSS layers, dead-rule pruning, class compaction |
        | Content & Code | `EsperluetteMarkdown`, `AemiMarkdown`, `AemiFrontMatter`, `AemiLexers` | CommonMark + GFM, YAML/TOML/JSON front matter, syntax highlighting |
        | Assets & i18n | `EsperluetteAssets`, `EsperluetteSVG`, `EsperluetteLocalization` | `.xcstrings` String Catalogs, CLDR plurals, LQIP extraction, Hausdorff-verified SVG optimization, font subsetting |
        | Publishing | `EsperluettePublish`, `EsperluetteTheme`, `EsperluetteCLI` | Parallel site builds, `SiteAuditor`, feeds, `llms.txt`, Agent Discovery, `esperluette dev` / `init` |
        | Opt-In Live UI | `Ampersand` | Live state & formulas, keyed lists, streaming HTML, `ClientProjection`, `Authorized<Cap>`, offline sync, `BinaryWireFrame` |

        ## Two Products, Clean Separation

        - **`Esperluette` (Static Default · `0 B` JS):** Imports core, HTML, localization, SVG, assets, Markdown, publishing, theme, and macros. Does **not** re-export `Ampersand`. Static pages emit `Content-Security-Policy: script-src 'none'`.
        - **`Ampersand` (Opt-In Live UI & Streaming):** Depends only on `EsperluetteCore`, `EsperluetteHTML`, `AemiCSS`, `AemiHTML`, `AemiJSON`, `AemiDigest`, and `AemiHTTP`. Add `.product(name: "Ampersand", package: "Esperluette")` only to targets that serve live pages.

        ## Ampersand Module Map

        Every public building block in `Sources/Ampersand/`:

        | Area | Public Types | What It Does |
        | --- | --- | --- |
        | State & Formulas | `Signal<Value>`, `Derived<Value>`, `ReactiveExpr`, `ReactiveStmt`, `ReactiveIRModule` | Typed client state and derived expressions using Swift operators (`+`, `-`, `*`, `==~`, `!=~`, `<`, `&&`, `!`, `.when(then:else:)`) |
        | Live Views | `ReactiveText`, `ReactiveClassToggle`, `ReactiveActionTrigger`, `ReactiveForEach`, `ReactiveIRPreferenceKey` | Typed HTML views that render SSR markup and register live text, class toggles, delegated clicks, and keyed lists automatically |
        | Document & CSS | `AmpersandDocument`, `AmpersandThemeBundle`, `ReactiveJSCompiler` | Single-compile compacted `AemiCSS` bundles, zero-raw-HTML document rendering, and deterministic ES modules with SHA-256 SRI/CSP hashes |
        | Streaming & HTTP | `ReactiveStreamingSSR`, `AmpersandHTTP` | Out-of-order `AsyncSlot` streaming via `adoptNode`, strict CSP + Trusted Types headers, optional COOP/COEP isolation, Foundation-free JSON/asset helpers |
        | Security & Data | `ClientProjection`, `NormalizedEntityGraph`, `Capability`, `Authorized<Cap>`, `CapabilityAuthority` | Compile-time server→client DTO filtering, escaped `__es_state` data island, unforgeable permission tokens |
        | Offline Sync & Binary | `HybridLogicalClock`, `OptimisticRebaseEngine`, `SyncMutation`, `SyncConflict`, `BinaryWireFrame` | Causal HLC timestamps, idempotent field-level merge with explicit conflicts, 16-byte little-endian binary WebSocket frames |
        | Browser Runtimes | `ReactiveKernelRuntime`, `SyncWorkerRuntime` | Zero-`innerHTML`, Trusted-Types-clean `es-kernel.js` (`3.7 KB` gzipped) and IndexedDB + SSE `es-sync-worker.js` (`3.4 KB` gzipped) |

        ## How a Live Request Flows

        1. **Boot once:** `AmpersandThemeBundle.compile` optimizes and compacts your `AemiCSS.StyleSheet` once at startup, caching CSS bytes and `classMap`.
        2. **Check access & project data:** `CapabilityAuthority.authorize` mints `Authorized<Cap>` for privileged actions; server models convert to `ClientProjection` DTOs inside `NormalizedEntityGraph`.
        3. **Render & compile:** `AmpersandDocument.render` outputs typed HTML with compacted classes and collects bindings; `ReactiveJSCompiler.compile` emits a small ES module using the same `classMap`.
        4. **Stream & update:** `ReactiveStreamingSSR.streamDocument` flushes the shell immediately, streams `AsyncSlot` templates as slow queries finish, and lets `es-kernel.js` handle surgical browser updates.

        See **Guide 10 (Comparisons & Benchmarks)** for measured payload, throughput, memory, and browser list-update comparisons against React + Vite, MERN (Node/Express/React), and Qwik.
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
