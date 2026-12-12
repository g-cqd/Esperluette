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
        | Publishing | `EsperluettePublish`, `EsperluetteTheme`, `EsperluetteCLI` | Parallel site builds, `SiteAuditor`, feeds, `llms.txt`, Agent Discovery, `esperluette dev` (`--live`) / `init` |
        | Opt-In Live UI | `Ampersand` | Live state & formulas, `KeyPath`-checked `LiveList`, streaming HTML, SSE Hot Reload, `ClientProjection`, `Authorized<Cap>`, offline sync, `BinaryWireFrame` |

        ## Two Products, Clean Separation

        - **`Esperluette` (Static Default · `0 B` JS):** Imports core, HTML, localization, SVG, assets, Markdown, publishing, theme, and macros. Does **not** re-export `Ampersand`. Static pages emit `Content-Security-Policy: script-src 'none'`.
        - **`Ampersand` (Opt-In Live UI & Streaming):** Depends only on `EsperluetteCore`, `EsperluetteHTML`, `AemiCSS`, `AemiHTML`, `AemiJSON`, `AemiDigest`, and `AemiHTTP`. Add `.product(name: "Ampersand", package: "Esperluette")` only to targets that serve live pages.

        ## Ampersand Module Map

        Every public building block in `Sources/Ampersand/`:

        | Area | Public Types | What It Does |
        | --- | --- | --- |
        | State & Formulas | `Signal<Value>`, `Derived<Value>`, `LiveExpr`, `LiveIR`, `LiveIRPreferenceKey` | Self-tracking client state & formulas with Swift operators and string interpolation (`"\\(openCount) open"`) |
        | Live Views & Overlays | `LiveText`, `LiveToggle`, `LiveButton`, `LiveList<Item>`, `LiveVirtualList<Item>`, `LiveTable<Item>`, `LiveDialog`, `LivePopover` | Typed HTML views, monomorphic compiled lists, recycled 100k virtual lists, zero-custom-JS `LiveTable`, native `<dialog>`, W3C Popover API, and `inlineSVG` |
        | Document, Shell & CSS | `AmpersandDocument`, `AmpersandShell`, `AmpersandPageCache`, `AmpersandThemeBundle`, `AmpersandCompiler` | Single-compile compacted `AemiCSS` (external or CSP-hashed `inlineCSS`), `72k req/s` un-cached personalized `AmpersandShell`, `89k req/s` `AmpersandPageCache` |
        | Streaming, Server & Dev | `AmpersandStream`, `AmpersandServer`, `AmpersandHTTP`, `AmpersandHotReload` | Out-of-order `AsyncSlot` streaming, explicit concurrency profiles (`.publicDefault`/`.behindProxy`), SSE CSS HMR & `esperluette dev --live` |
        | Security & Data | `ClientProjection`, `NormalizedEntityGraph`, `FrozenEntityGraph`, `Capability`, `Authorized<Cap>` | Compile-time server→client DTO filtering, pre-frozen `__es_state` data island, unforgeable permission tokens |
        | Offline Sync & Binary | `HybridLogicalClock`, `OptimisticRebaseEngine`, `SyncMutation`, `SyncConflict`, `BinaryWireFrame` | Causal HLC timestamps, idempotent field-level merge with explicit conflicts, 16-byte little-endian binary WebSocket frames |
        | Browser Runtimes | `AmpersandKernel`, `SyncWorkerRuntime` | Zero-`innerHTML`, Trusted-Types-clean `es-kernel.js` (`4.0 KB` gzipped) and IndexedDB + SSE `es-sync-worker.js` (`3.4 KB` gzipped) |

        ## How a Live Request Flows

        1. **Boot once:** `AmpersandThemeBundle.compile` compacts CSS once; one `AmpersandDocument.render(..., collectIR: true)` pass feeds `AmpersandCompiler.compile` to build `/assets/js/app.js` and `AmpersandStream.documentHeaders(...)` once in RAM.
        2. **Authorize & project:** `CapabilityAuthority.authorize` mints `Authorized<Cap>` for privileged writes; server models convert to `ClientProjection` DTOs inside `NormalizedEntityGraph`.
        3. **Render fast:** per-request `AmpersandDocument.render(..., collectIR: false)` writes pre-encoded UTF-8 bytes directly (`20,359 req/s`, `1.64 ms` p99, `13.7 MB` RAM).
        4. **Stream or update live:** return `AmpersandDocument.response` for instant HTML, or `AmpersandStream.streamDocument` for concurrent `AsyncSlot` streaming, while `es-kernel.js` applies surgical updates in the browser.

        See **Guide 10 (Comparisons & Benchmarks)** for measured payload, throughput, memory, and Chrome list benchmarks against React + Vite, MERN (Node/Express/React), Bun, and Qwik.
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
