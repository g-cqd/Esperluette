# Esperluette & Ampersand

A pure-Swift 6.4 web stack built on the [Aemi](https://github.com/g-cqd/Aemi) package family — zero Node.js, zero `node_modules`, zero bundler config:

- **`Esperluette`** — a SwiftUI-inspired static site generator shipping **`0 B` of JavaScript** (`Content-Security-Policy: script-src 'none'`) by default.
- **`Ampersand`** *(opt-in library product)* — live browser updates, `KeyPath`-checked `LiveList`, streaming HTML, SSE Hot Reload (`esperluette dev --live`), capability-checked APIs, offline sync, and binary WebSockets written in the same typed `EsperluetteHTML` and `AemiCSS` code, backed by a **4.0 KB gzipped** zero-`innerHTML` kernel.

Importing `Esperluette` never pulls in `Ampersand`: static sites stay strictly zero-JavaScript.

---

## Choosing a Product

| Product | JavaScript Shipped | Use When |
| --- | --- | --- |
| `Esperluette` | **0 B** (opt-in per-route `SiteScript` available) | Static sites: documentation, blogs, portfolios, marketing sites, bilingual studio sites |
| `Ampersand` | **5.0 KB gzipped** typical total (`4.0 KB` kernel + `1.0 KB` compiled page) | Live web apps: dashboards, forms, streaming pages, WebSocket feeds, offline tools |

Granular sub-products (`EsperluetteCore`, `EsperluetteHTML`, `EsperluetteLocalization`, `EsperluetteSVG`, `EsperluetteAssets`, `EsperluetteMarkdown`, `EsperluettePublish`, `EsperluetteTheme`) are also exported individually.

---

## Measured Comparison (Same Task Board App)

Measured on Apple M3 (16 GB RAM), Swift 6.4.2 (`-c release`), Bun 1.4.4, Node.js v26.13.1, and Headless Chrome Canary (median of 3 runs; full methodology and honest trade-offs in [`DocsSite/content/guides/10-comparisons-and-benchmarks.md`](./DocsSite/content/guides/10-comparisons-and-benchmarks.md)):

| Metric | Esperluette (Static) | Ampersand (`06` Release) | Qwik 1.12 + Vite 6 | React 19 + Vite 6 | MERN SSR (Node 26) | Express + React SSR (Bun 1.4) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Browser JS (gzipped) | **`0 B`** | **`5.0 KB`** total | `1.6 KB` init / `24.2 KB` total | `69.4 KB` *(14×)* | `69.4 KB` | `69.4 KB` |
| Browser JS heap (200 rows) | `0 MB` | **`0.96 MB`** | — | `2.35 MB` *(2.4×)* | — | — |
| 200-row sync mount / reverse | — | `5.9 ms` / **`5.3 ms`** | — | **`4.0 ms`** / `5.9 ms` | — | — |
| Server SSR `GET /` (c=16) | Static CDN | **`20,359 req/s`** *(p99 `1.64 ms`)* | — | SPA only | `11,484 req/s` *(p99 `4.34 ms`)* | `18,725 req/s` *(p99 `2.97 ms`)* |
| Streaming SSR + `AsyncSlot` | — | **`17,187 req/s`** *(p99 `2.11 ms`)* | — | — | — | — |
| Server RAM (RSS) | — | **`13.7 MB`** | — | — | `86.8 MB` *(6.3×)* | `94.1 MB` *(6.9×)* |
| Production footprint | Static folder | **`9.5 MB`** single binary | `38.8 MB` `node_modules` | `35.7 MB` `node_modules` | `10.2 MB+` `node_modules` | `10.2 MB+` `node_modules` |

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

### Live Page (`Ampersand` · Auto-Tracked Signals + `KeyPath`-Checked `LiveList`)

```swift
internal import Ampersand
internal import EsperluetteCore
internal import EsperluetteHTML

let openCount = Signal("openCount", initial: snapshot.openCount)
let doneCount = Signal("doneCount", initial: snapshot.doneCount)
let total = Derived<Int>("total", openCount + doneCount)
let hasOpen = Derived<Bool>("hasOpen", openCount > 0)
let badgeText = Derived<String>("badgeText", hasOpen.when(then: "\(openCount) open", else: "All clear"))

let page = AmpersandDocument.render(
    title: "Live Board",
    theme: theme,
    cssPath: cssPath,
    modulePath: "/assets/js/board-app.js",
    entityGraph: graph,
    hotReload: isDev
) {
    main(classes: [BoardTheme.boardShell]) {
        LiveToggle(when: hasOpen, toggle: BoardTheme.boardBadgeAlert, initial: snapshot.openCount > 0, tag: "span", classes: [BoardTheme.boardBadge]) {
            LiveText(badgeText, initial: "\(snapshot.openCount) open")
        }
        LiveText(total, initial: "\(snapshot.tasks.count)", tag: "strong")
        LiveList("tasksList", hostID: "task-list", key: "id", of: TaskProjection.self) { row in
            div(classes: [BoardTheme.boardRow]) {
                row.text("id", \.id)
                row.text("title", \.title)
                row.pill("status", \.status, classes: [BoardTheme.boardPill], when: ["DONE": BoardTheme.boardPillDone, "OPEN": BoardTheme.boardPillOpen])
                row.actionButton("Toggle", action: "toggleTask", id: "id", \.id, classes: [BoardTheme.boardBtn])
            }
        }
    }
}
// Zero manual `ir.signals = [...]` — compile once at boot:
let compiled = AmpersandCompiler.compile(page.ir, classMap: theme.classMap)
```

### Hot Reload in Dev Mode

```sh
esperluette dev --live --target App --port 8080
```

---

## Progressive Examples & Guides

See [`Examples/README.md`](./Examples/README.md) for six runnable Swift packages:

1. [`Examples/01-hello-world`](./Examples/01-hello-world) — Minimal 1-file static site (~35 lines, 0 B JS)
2. [`Examples/02-personal-card`](./Examples/02-personal-card) — Multi-page site with `@Environment(\.route)`, `@Tokens`, and typed `AemiCSS`
3. [`Examples/03-design-system`](./Examples/03-design-system) — Reusable `@Component` / `@Style` views and `@Entry` `ComponentStyle` overrides
4. [`Examples/04-markdown-blog`](./Examples/04-markdown-blog) — `ContentCollection`, `MarkdownView`, tag pages, JSON-LD, and RSS/Atom feeds
5. [`Examples/05-bilingual-studio`](./Examples/05-bilingual-studio) — Bilingual EN/FR studio with `.xcstrings`, `ObfuscatedText`, OpenGraph, and Agent Discovery
6. [`Examples/06-ampersand-live-board`](./Examples/06-ampersand-live-board) — Live `Ampersand` Task Board with `Signal`/`Derived`, `LiveText`/`LiveToggle`/`LiveList`, `ClientProjection`, `Authorized<Cap>`, `AmpersandStream`, and `AmpersandHotReload`

All 10 progressive guides (including **Guide 10: Comparisons & Benchmarks**) live in [`DocsSite/content/guides/`](./DocsSite/content/guides), and all 5 reproducible head-to-head benchmark suites live in [`Benchmarks/`](./Benchmarks/README.md).

---

## Development & Verification

```sh
swift test --filter AmpersandTests
ESPERLUETTE_DEV=1 ESPERLUETTE_LOCAL_DEPS=1 swift test --disable-xctest
Scripts/verify-examples.sh
.ci/swift-ci run quality
```
