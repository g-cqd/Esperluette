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
        | Opt-In Reactivity | `Ampersand` | Tierless push-pull signals, keyed-LIS lists, streaming SSR, `ClientProjection`, `Authorized<Cap>`, HLC optimistic rebase, `BinaryWireFrame` |

        ## Two Products, Strict Separation

        - **`Esperluette` (Static Default · `0 B` JS):** Imports core, HTML, localization, SVG, assets, Markdown, publishing, theme, and macros. Does **not** re-export `Ampersand`. Static pages emit `Content-Security-Policy: script-src 'none'`.
        - **`Ampersand` (Opt-In Reactive Companion):** Depends only on `EsperluetteCore`, `EsperluetteHTML`, `AemiCSS`, `AemiHTML`, `AemiJSON`, `AemiDigest`, and `AemiHTTP`. Add `.product(name: "Ampersand", package: "Esperluette")` only in targets that need live client interactivity or streaming server responses.

        ## Ampersand Module & API Reference

        Every public building block in `Sources/Ampersand/`:

        | Area | Public Types | Role |
        | --- | --- | --- |
        | State & Expressions | `Signal<Value>`, `Derived<Value>`, `ReactiveExpr`, `ReactiveStmt`, `ReactiveIRModule` | Phantom-typed signals, glitch-free derived expressions with Swift operators (`+`, `-`, `*`, `==~`, `!=~`, `<`, `&&`, `!`, `.when(then:else:)`) |
        | Reactive Views | `ReactiveText`, `ReactiveClassToggle`, `ReactiveActionTrigger`, `ReactiveForEach`, `ReactiveIRPreferenceKey` | Typed SSR HTML views that bubble bindings, O(1) delegated handlers, and dynamic CSS tokens automatically up the render pass |
        | Document & CSS | `AmpersandDocument`, `AmpersandThemeBundle`, `ReactiveJSCompiler` | Single-compile compacted `AemiCSS` theme bundles, zero-raw-HTML SSR document rendering, and deterministic ES module compilation with SHA-256 SRI/CSP digests |
        | Streaming & HTTP | `ReactiveStreamingSSR`, `AmpersandHTTP` | Out-of-order `AsyncSlot` streaming via `adoptNode`, strict CSP + Trusted Types headers, optional COOP/COEP cross-origin isolation, Foundation-free JSON/asset helpers |
        | Security & Data | `ClientProjection`, `NormalizedEntityGraph`, `Capability`, `Authorized<Cap>`, `CapabilityAuthority` | Compile-time server→client DTO projection, HTML5-escaped `__es_state` entity store, unforgeable object-capability RBAC |
        | Offline Sync & Binary | `HybridLogicalClock`, `OptimisticRebaseEngine`, `SyncMutation`, `SyncConflict`, `BinaryWireFrame` | Causal HLC timestamps, idempotent field-level merge with explicit conflicts, 16-byte little-endian binary WebSocket frames |
        | Embedded Runtimes | `ReactiveKernelRuntime`, `SyncWorkerRuntime` | Zero-`innerHTML`, Trusted-Types-clean `es-kernel.js` (~3.8 KB gzipped) and IndexedDB + SSE `es-sync-worker.js` (~3.4 KB gzipped) |

        ## How a Reactive Request Flows

        1. **Boot once:** `AmpersandThemeBundle.compile` optimizes and compacts your `AemiCSS.StyleSheet` once, caching CSS bytes and `classMap`.
        2. **Authorize & project:** `CapabilityAuthority.authorize` mints `Authorized<Cap>` for privileged reads/writes; server models convert to `ClientProjection` DTOs inside `NormalizedEntityGraph`.
        3. **Render & compile:** `AmpersandDocument.render` renders typed `EsperluetteHTML` + `Ampersand` views using `theme.classMap` and collects `ReactiveIRModule`; `ReactiveJSCompiler.compile` turns that IR into a deterministic ES module using the exact same compacted classes.
        4. **Stream & update:** `ReactiveStreamingSSR.streamDocument` flushes the shell immediately, streams `AsyncSlot` templates out of order, and hands live updates to `es-kernel.js` (push-pull DAG + Keyed LIS `moveBefore()`) and optional Web Workers (`SyncWorkerRuntime` or `BinaryWireFrame`).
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
