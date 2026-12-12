# Esperluette & Ampersand

A pure-Swift 6.4 web platform built on the [Aemi](https://github.com/g-cqd/Aemi) package family:

- **`Esperluette`** — a SwiftUI-inspired static site generator shipping **`0 B` of JavaScript** (`Content-Security-Policy: script-src 'none'`) by default.
- **`Ampersand`** *(opt-in library product)* — a tierless reactive companion for interactive dashboards, live WebSocket feeds, and offline-first web apps, compiled from the same typed `EsperluetteHTML` and `AemiCSS` views with zero `innerHTML` sinks.

Importing `Esperluette` never pulls in `Ampersand`: static sites stay strictly zero-JavaScript.

---

## Choosing a Product

| Product | JavaScript Shipped | Use When |
| --- | --- | --- |
| `Esperluette` | **0 B** (opt-in per-route `SiteScript` available) | Static sites: documentation, blogs, portfolios, marketing sites, bilingual studio sites |
| `Ampersand` | ~3.8 KB gzipped kernel (`es-kernel.js`) + compiled bindings | Dynamic web apps needing reactive signals, keyed-LIS lists, out-of-order streaming SSR, capability-checked APIs, offline HLC sync, or binary WebSockets |

Granular sub-products (`EsperluetteCore`, `EsperluetteHTML`, `EsperluetteLocalization`, `EsperluetteSVG`, `EsperluetteAssets`, `EsperluetteMarkdown`, `EsperluettePublish`, `EsperluetteTheme`) are also exported individually.

---

## Highlights

### Esperluette (Static Site Generator · Zero-JS Default)

- **SwiftUI-like DSL & Environment:** `var body: some View`, `@Environment(\.route | \.localeIdentifier)`, `@Entry` on `EnvironmentValues`, `@Page`, `@Routes`, `@Subroutes`, `@Stores` / `@Store`, `@Tokens` / `@CSSTokens`, `@Component` / `@Style`, and `ComponentStyle` superseding.
- **Typed HTML5 + `AemiCSS` Optimizer:** compile-time WHATWG HTML5 content models (including interactive `canvas`, `template`, and `fieldLabel`) paired with layered `AemiCSS` rules that prune dead selectors, factor shared styles, inline critical CSS, and compact class names in release builds.
- **Batteries-Included Publishing:** `ContentCollection` (YAML/TOML/JSON front matter, draft filtering, reading time, tag grouping), `MarkdownView` with `AemiLexers` syntax highlighting, RSS 2.0 & Atom 1.0 feeds, Xcode 26 `.xcstrings` localization, 1200×630 OpenGraph cards, LQIP image extraction, Hausdorff-verified SVG optimization, `sitemap.xml`, `robots.txt`, `llms.txt`, Markdown page twins, Agent Discovery, and Cloudflare/GitHub Pages deployment presets.
- **Fast CLI & Auditing:** `esperluette init` scaffolds a working site; `esperluette dev` skips Swift recompilation when only Markdown/JSON/assets change; `SiteAuditor` checks HTML5, CSS, WCAG 2.1, and internal links on every build.

### Ampersand (Opt-In Tierless Reactivity)

- **Glitch-Free Push-Pull Reactive DAG:** phantom-typed `Signal<Value>` and `Derived<Value>` handles with Swift operators (`+`, `-`, `*`, `==~`, `!=~`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, `.when(then:else:)`) compiled by `ReactiveJSCompiler` into deterministic ES modules with SHA-256 SRI/CSP hashes.
- **Zero-`innerHTML` DOM Bindings & Keyed-LIS Lists:** `ReactiveText` (`HTMLPhrasingView`), `ReactiveClassToggle` (automatic CSS class rescue so `AemiCSSOptimizer` never prunes dynamic classes), `ReactiveActionTrigger` (O(1) document-delegated events), and `ReactiveForEach` (`<template>` cloning + $O(n \log n)$ Keyed LIS + W3C `moveBefore()`).
- **Single-Compile CSS & Streaming SSR:** `AmpersandThemeBundle.compile` compacts CSS once at startup; `AmpersandDocument.render` emits zero-raw-HTML shells; `ReactiveStreamingSSR.streamDocument` streams concurrent `AsyncSlot` chunks out of order via `adoptNode` with strict CSP, Trusted Types (`require-trusted-types-for 'script'`), and optional COOP/COEP cross-origin isolation.
- **Compile-Time Security Boundaries:** `ClientProjection` blocks internal server models from entering `NormalizedEntityGraph` (`<script type="application/json" id="__es_state">`), and `Authorized<Cap>` (`fileprivate init`, minted solely via `CapabilityAuthority.authorize`) enforces RBAC at compile time.
- **Offline-First Sync & Binary Streams:** `HybridLogicalClock`, `OptimisticRebaseEngine` (idempotent field-level merge + explicit `SyncConflict` records), `SyncWorkerRuntime` (IndexedDB + SSE worker, ~3.4 KB gzipped), `BinaryWireFrame` (16-byte little-endian binary WebSocket frames), and `AmpersandHTTP`.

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

### Reactive Page (`Ampersand` · Typed Signals + Keyed-LIS List)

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

See [`Examples/README.md`](./Examples/README.md) for six runnable, step-by-step Swift packages:

1. [`Examples/01-hello-world`](./Examples/01-hello-world) — Minimal 1-file static site (~35 lines, 0 B JS)
2. [`Examples/02-personal-card`](./Examples/02-personal-card) — Multi-page site with `@Environment(\.route)`, `@Tokens`, and typed `AemiCSS`
3. [`Examples/03-design-system`](./Examples/03-design-system) — Reusable `@Component` / `@Style` views and `@Entry` `ComponentStyle` overrides
4. [`Examples/04-markdown-blog`](./Examples/04-markdown-blog) — `ContentCollection`, `MarkdownView`, tag pages, JSON-LD, and RSS/Atom feeds
5. [`Examples/05-bilingual-studio`](./Examples/05-bilingual-studio) — Full production EN/FR studio with `.xcstrings`, `ObfuscatedText`, OpenGraph, and Agent Discovery
6. [`Examples/06-ampersand-reactive`](./Examples/06-ampersand-reactive) — Live `Ampersand` Task Board with `Signal`/`Derived`, `ReactiveForEach`, `ClientProjection`, `Authorized<Cap>`, `ReactiveStreamingSSR`, and `OptimisticRebaseEngine`

Full progressive guides (01 through 09) and the module architecture reference live in [`DocsSite/`](./DocsSite/content/guides).

---

## Development & Verification

```sh
swift test --filter AmpersandTests
ESPERLUETTE_DEV=1 ESPERLUETTE_LOCAL_DEPS=1 swift test --disable-xctest
Scripts/verify-examples.sh
.ci/swift-ci run quality
```
