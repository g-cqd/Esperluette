# Esperluette & Ampersand

A pure-Swift 6.4 web stack built on the [Aemi](https://github.com/g-cqd/Aemi) package family — zero Node.js, zero `node_modules`, zero bundler config:

- **`Esperluette`** — a SwiftUI-inspired static site generator shipping **`0 B` of JavaScript** (`Content-Security-Policy: script-src 'none'`) by default, with an automatic **`@Page` ↔ `Ampersand` bridge** whenever a static page opts into any `Live*` view.
- **`Ampersand`** *(opt-in library product)* — live browser updates (`Signal`, `Derived`, `LiveText`, `LiveToggle`, `LiveButton`), `KeyPath`-checked `LiveList`, recycled-DOM & server-windowed `LiveVirtualList`, zero-JS-boilerplate `LiveTable`, `LiveForm` + `AmpersandValidator`, native `LiveDialog` / `LivePopover` / `LiveCommandPalette`, persistent `AmpersandShell` (`rawHoles`) + Trusted-Types soft SPA router (`.router`, `.urlSync`, `.dragDrop`, `.wsSync`), `AmpersandSession` HMAC-SHA256 `HttpOnly` cookies, streaming HTML, SSE Hot Reload (`esperluette dev --live`), capability-checked APIs, offline HLC sync, and binary WebSockets — backed by a composable, tree-shaken zero-`innerHTML` kernel (`1.5 KB` gz counter / `4.1 KB` gz task board).

Importing `Esperluette` never pulls in `Ampersand`: static sites stay strictly zero-JavaScript.

---

## Choosing a Product

| Product | JavaScript Shipped | Use When |
| --- | --- | --- |
| `Esperluette` | **0 B** (opt-in per-route `SiteScript` available) | Static sites: documentation, blogs, portfolios, marketing sites, bilingual studio sites |
| `Ampersand` | **5.0 KB gzipped** typical total (`4.0 KB` kernel + `1.0 KB` compiled page) | Live web apps: dashboards, forms, streaming pages, WebSocket feeds, offline tools |

Granular sub-products (`EsperluetteCore`, `EsperluetteHTML`, `EsperluetteLocalization`, `EsperluetteSVG`, `EsperluetteAssets`, `EsperluetteMarkdown`, `EsperluettePublish`, `EsperluetteTheme`) are also exported individually.

---

## Measured Comparison (Speed-Demon Showdown · Apple M3 · Release)

Measured on Apple M3 (16 GB RAM), Swift 6.4.2 (`-c release`), Go 1.26, Bun 1.4.4, Node.js 26.13, and Headless Chrome Canary (reproducible suites in [`Benchmarks/`](./Benchmarks/README.md); full write-up in [`Guide 10`](./DocsSite/content/guides/10-comparisons-and-benchmarks.md)):

| Metric | Esperluette (Static) | **Ampersand (Swift 6.4)** | SolidJS 1.9 | Svelte 5 | Preact 10 | React 19 | Go 1.26 `net/http` | Hono + Bun 1.4 | Fastify 5 + Node 26 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Browser JS (gzip) | **`0 B`** | `4.1 KB` *(single file)* | **`4.0 KB`** | `15.5 KB` | `6.0 KB` | `69.4 KB` | — | — | — |
| Browser JS Heap (200 rows) | `0 MB` | **`1.44 MB`** | `1.70 MB` | `4.62 MB` | `3.17 MB` | `2.35 MB` | — | — | — |
| 200-row mount / reverse | — | `2.5` / `2.5 ms` | **`1.9`** / **`2.4 ms`** | `2.4` / `3.7 ms` | `2.1` / `2.5 ms` | `4.0` / `5.9 ms` | — | — | — |
| Server `GET /` (c=16) | Static CDN | **`89,481 req/s`** | — | — | — | `11,484` *(MERN)* | `98,297 req/s` | **`130,411 req/s`** | `84,991 req/s` |
| 200 Async Streams TTFB p50 | — | **`7.6 ms`** | — | — | — | `60.7 ms` *(Stream)* | `11.0 ms` | `7.8 ms` | `7.7 ms` |
| Server RAM (RSS) | — | **`11.7 MB`** | — | — | — | `86.8–159.5 MB` | `20.2 MB` | `45.5 MB` | `87.7 MB` |

- **Real third-party `shadcn/ui` v4 Tasks (`Suite 02`):** `8.8 KB` vs `105.0 KB` JS (**12× smaller**), `68 ms` vs `144 ms` FCP (**2.1× faster**), `1.77 MB` vs `7.64 MB` heap (**4.3× less**), **`20,039 req/s`** SSR, `EXACT MATCH: true`.
- **100,000-row virtualized list (`Suite 04`):** **`29.6 ms`** 60-step sweep vs React + `@tanstack/react-virtual` **`44.5 ms`** (**1.5× faster**, **17× smaller JS**).
- **Diverse real-world workloads (`Suite 07`):** **`72,163 req/s`** un-cached personalized per-user SSR (`AmpersandShell`, beating Go `69.4k` and Node `63.7k`), **`30,795 req/s`** (`1.05 ms` p99, `13.3 MB` RAM) on disk-backed SQLite WAL (80/20 R/W), **`1,681 MB/s`** streaming 20 MB upload + SHA-256 (`+0.0 MB` RAM), `10,000/10,000` WebSocket fan-out frames, and `0`-custom-JS `LiveTable`.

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
