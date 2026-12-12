# Esperluette & Ampersand

A pure-Swift 6.4 web stack built on the [Aemi](https://github.com/g-cqd/Aemi) package family — zero Node.js, zero `node_modules`, zero bundler config:

- **`Esperluette`** — a SwiftUI-inspired static site generator shipping **`0 B` of JavaScript** (`Content-Security-Policy: script-src 'none'`) by default.
- **`Ampersand`** *(opt-in library product)* — live browser updates, keyed lists, streaming HTML, capability-checked APIs, offline sync, and binary WebSockets written in the same typed `EsperluetteHTML` and `AemiCSS` code, backed by a **3.7 KB gzipped** zero-`innerHTML` kernel.

Importing `Esperluette` never pulls in `Ampersand`: static sites stay strictly zero-JavaScript.

---

## Choosing a Product

| Product | JavaScript Shipped | Use When |
| --- | --- | --- |
| `Esperluette` | **0 B** (opt-in per-route `SiteScript` available) | Static sites: documentation, blogs, portfolios, marketing sites, bilingual studio sites |
| `Ampersand` | **4.7 KB gzipped** typical total (`3.7 KB` kernel + `1.0 KB` compiled page) | Live web apps: dashboards, forms, streaming pages, WebSocket feeds, offline tools |

Granular sub-products (`EsperluetteCore`, `EsperluetteHTML`, `EsperluetteLocalization`, `EsperluetteSVG`, `EsperluetteAssets`, `EsperluetteMarkdown`, `EsperluettePublish`, `EsperluetteTheme`) are also exported individually.

---

## Measured Comparison (Same Task Board App)

Measured on Apple M3 (16 GB RAM), Swift 6.4.2 (`-c release`), Bun 1.4.4, Node.js v26.13.1, and Headless Chrome Canary (median of 3 runs; full methodology and honest trade-offs in [`DocsSite/content/guides/10-comparisons-and-benchmarks.md`](./DocsSite/content/guides/10-comparisons-and-benchmarks.md)):

| Metric | Esperluette (Static) | Ampersand (`06` Release) | Qwik 1.12 + Vite 6 | React 19 + Vite 6 | MERN SSR (Node 26 + Express 5 + React 19) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Browser JS (gzipped) | **`0 B`** | **`4.7 KB`** total | `1.6 KB` init / `24.2 KB` total | `69.4 KB` *(14.8×)* | `69.4 KB` *(client bundle)* |
| Browser JS heap | `0 MB` | **`0.73 MB`** | — | `1.65 MB` *(2.3×)* | — |
| 200-row keyed mount / reverse | — | **`2.2 ms` / `12.3 ms`** | — | `13.4 ms` / `24.7 ms` | — |
| Server SSR `GET /` (1k req, c=16) | Static CDN | **`12,099 req/s`** *(p99 `3.07 ms`)* | — | SPA (client-only) | `11,484 req/s` *(p99 `4.34 ms`)* |
| Server RAM (RSS) | — | **`15.2 MB`** | — | — | `86.8 MB` *(5.7×)* |
| `node_modules` on disk | `0` | **`0`** *(1 native binary)* | `38.8 MB` (`510` files) | `35.7 MB` (`2,266` files) | `10.2 MB+` (`648+` files) |

*(Note: running the same Express 5 + React 19 SSR server on Bun 1.4 reached `18,725 req/s` on the 3-row string template, at `94.1 MB` RSS — 6.2× Ampersand's memory.)*

---

## Highlights

### Esperluette (Static Sites · 0 B JS)

- **SwiftUI-like DSL & Environment:** `var body: some View`, `@Environment(\.route | \.localeIdentifier)`, `@Entry` on `EnvironmentValues`, `@Page`, `@Routes`, `@Subroutes`, `@Stores` / `@Store`, `@Tokens` / `@CSSTokens`, `@Component` / `@Style`, and `ComponentStyle` superseding.
- **Typed HTML5 + `AemiCSS` Optimizer:** compile-time WHATWG HTML5 content models (including `canvas`, `template`, and `fieldLabel`) paired with layered `AemiCSS` rules that prune dead selectors, factor shared styles, inline critical CSS, and compact class names in release builds.
- **Batteries-Included Publishing:** `ContentCollection` (YAML/TOML/JSON front matter, draft filtering, reading time, tag grouping), `MarkdownView` with `AemiLexers` syntax highlighting, RSS 2.0 & Atom 1.0 feeds, Xcode 26 `.xcstrings` localization, 1200×630 OpenGraph cards, LQIP image extraction, Hausdorff-verified SVG optimization, `sitemap.xml`, `robots.txt`, `llms.txt`, Markdown page twins, Agent Discovery, and Cloudflare/GitHub Pages presets.
- **Fast CLI & Built-In Audit:** `esperluette init` scaffolds a site; `esperluette dev` skips Swift recompilation when only content/assets change; `SiteAuditor` checks HTML5, CSS, WCAG 2.1, and internal links on every build.

### Ampersand (Opt-In Live UI & Streaming)

- **Simple State & Formulas:** typed `Signal<Value>` and `Derived<Value>` with regular Swift operators (`+`, `-`, `*`, `==~`, `!=~`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, `.when(then:else:)`) compiled into deterministic ES modules with SHA-256 SRI/CSP hashes.
- **Zero-`innerHTML` DOM Updates & Keyed Lists:** `ReactiveText` (`HTMLPhrasingView`), `ReactiveClassToggle` (automatic CSS class rescue), `ReactiveActionTrigger` (single document-level event listener), and `ReactiveForEach` (`<template>` cloning + Keyed LIS `moveBefore()`).
- **Single-Compile CSS & Streaming HTML:** `AmpersandThemeBundle.compile` compacts CSS once at startup; `AmpersandDocument.render` emits zero-raw-HTML shells; `ReactiveStreamingSSR.streamDocument` streams concurrent `AsyncSlot` chunks via `adoptNode` with strict CSP, Trusted Types (`require-trusted-types-for 'script'`), and optional COOP/COEP isolation.
- **Compile-Time Safety Boundaries:** `ClientProjection` blocks internal server models from entering `NormalizedEntityGraph`, and `Authorized<Cap>` (`fileprivate init`, minted solely via `CapabilityAuthority.authorize`) enforces permissions at compile time.
- **Offline Sync & Binary WebSockets:** `HybridLogicalClock`, `OptimisticRebaseEngine`, `SyncWorkerRuntime` (`3.4 KB` gzipped IndexedDB + SSE worker), `BinaryWireFrame` (16-byte little-endian binary frames), and `AmpersandHTTP`.

---

## Quick Taste

### Static Page (`Esperluette` · 0 B JS)

```swift
internal import Esperluette

@Page("/")
struct HomePage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: "Hello", description: "Zero-JS static page in Swift 6.4.")
    }

    var body: some View {
        SiteShell {
            a("Hello", href: "/")
        } content: {
            h1("Hello, world.")
            p("Compiled to valid HTML5, compacted AemiCSS, sitemap.xml, and llms.txt.")
        }
    }
}
```

### Live Page (`Ampersand` · Typed State + Keyed List)

```swift
internal import Ampersand
internal import EsperluetteCore
internal import EsperluetteHTML

let openCount = Signal<Int>("openCount", initial: 2)
let doneCount = Signal<Int>("doneCount", initial: 1)
let totalCount = Derived<Int>("totalCount", openCount + doneCount)

let rendered = AmpersandDocument.render(
    title: "Live Board",
    theme: theme,
    cssPath: "/assets/css/board.\(theme.sha256HexPrefix).css",
    modulePath: "/assets/js/board-app.js",
    entityGraph: graph
) {
    main(classes: [BoardTheme.boardShell]) {
        ReactiveText(id: "metric-total", initial: "3", expr: totalCount.expr, tag: "strong")
        ReactiveForEach(
            hostID: "task-list",
            templateID: "tpl-task-row",
            signalID: "tasksList",
            keyField: "id",
            slots: [
                .init(selector: "[data-f='title']", field: "title"),
                .init(selector: "[data-f='status']", field: "status", classWhenEq: ("DONE", BoardTheme.boardPillDone))
            ]
        ) {
            div(classes: [BoardTheme.boardRow]) {
                span(.data("f", "title")) { "" }
                span(classes: [BoardTheme.boardPill], .data("f", "status")) { "" }
            }
        }
    }
}

var ir = rendered.ir
ir.signals = [openCount.decl, doneCount.decl]
ir.derived = [totalCount.decl]
let compiled = ReactiveJSCompiler.compile(ir, classMap: theme.classMap)
```

---

## Progressive Examples & Guides

See [`Examples/README.md`](./Examples/README.md) for six runnable Swift packages:

1. [`Examples/01-hello-world`](./Examples/01-hello-world) — Minimal 1-file static site (~35 lines, 0 B JS)
2. [`Examples/02-personal-card`](./Examples/02-personal-card) — Multi-page site with `@Environment(\.route)`, `@Tokens`, and typed `AemiCSS`
3. [`Examples/03-design-system`](./Examples/03-design-system) — Reusable `@Component` / `@Style` views and `@Entry` `ComponentStyle` overrides
4. [`Examples/04-markdown-blog`](./Examples/04-markdown-blog) — `ContentCollection`, `MarkdownView`, tag pages, JSON-LD, and RSS/Atom feeds
5. [`Examples/05-bilingual-studio`](./Examples/05-bilingual-studio) — Bilingual EN/FR studio with `.xcstrings`, `ObfuscatedText`, OpenGraph, and Agent Discovery
6. [`Examples/06-ampersand-reactive`](./Examples/06-ampersand-reactive) — Live `Ampersand` Task Board with `Signal`/`Derived`, `ReactiveForEach`, `ClientProjection`, `Authorized<Cap>`, `ReactiveStreamingSSR`, and `OptimisticRebaseEngine`

All 10 progressive guides (including **Guide 10: Comparisons & Benchmarks**) live in [`DocsSite/content/guides/`](./DocsSite/content/guides).

---

## Development & Verification

```sh
swift test --filter AmpersandTests
ESPERLUETTE_DEV=1 ESPERLUETTE_LOCAL_DEPS=1 swift test --disable-xctest
Scripts/verify-examples.sh
.ci/swift-ci run quality
```
