---
title: "Ampersand: Live State, Formulas & Hot Reload"
summary: "Build live pages in Swift with Signal, Derived, LiveText, LiveToggle, LiveButton, and SSE Hot Reload — backed by a 4 KB kernel."
order: 7
category: "Ampersand"
---
Static HTML works great for pages that only change when you publish. It stops being enough when a user filters a table, clicks a toggle, or watches live numbers change on screen.

**`Ampersand`** is Esperluette's opt-in companion for **live pages**. You stay in one Swift package — writing typed `EsperluetteHTML` views and `AemiCSS` styles — while the server renders real HTML on the first response and compiles only the live bindings your views use into a small ES module backed by a **4.0 KB gzipped** kernel (`es-kernel.js`).

No Node.js, no `node_modules`, no bundler config, and no `innerHTML`.

> **Zero cost for static sites:** `Esperluette` does not re-export `Ampersand`. If you only import `Esperluette`, you still ship `0 B` of JavaScript.

## Adding `Ampersand` to `Package.swift`

Add `Ampersand`, `EsperluetteHTML`, and `AemiHTTP` only to targets that serve live pages (skipping the static site generator keeps your release binary under `10 MB`):

```swift
dependencies: [
    .product(name: "Ampersand", package: "Esperluette"),
    .product(name: "EsperluetteCore", package: "Esperluette"),
    .product(name: "EsperluetteHTML", package: "Esperluette"),
    .product(name: "AemiCSS", package: "AemiCSS"),
    .product(name: "HTTPCore", package: "AemiHTTP"),
    .product(name: "HTTPServer", package: "AemiHTTP"),
    .product(name: "HTTPTransport", package: "AemiHTTP")
]
```

## The Whole Mental Model in 4 Pieces

1. **`Signal`** — mutable state in the browser (`Signal("openCount", initial: 2)`).
2. **`Derived`** — a formula computed from signals using normal Swift operators and string interpolation (`Derived("badgeText", hasOpen.when(then: "\(openCount) open", else: "All clear"))`).
3. **Live Views (`LiveText`, `LiveToggle`, `LiveButton`, `LiveList`)** — typed `EsperluetteHTML` views that render initial HTML on the server and automatically register every signal, formula, CSS class, and click handler they reference.
4. **`AmpersandDocument.render` + `AmpersandCompiler.compile`** — renders pre-encoded UTF-8 HTML bytes and compiles the deterministic client ES module once at startup.

## Step 1 · Compile Your CSS Once (`AmpersandThemeBundle`)

Compile and compact your `AemiCSS` stylesheet **once when the server boots**. `AmpersandThemeBundle` caches the CSS bytes and `classMap` so the stylesheet, server HTML, and compiled client JS always share the exact same compacted class names:

```swift
internal import AemiCSS
internal import Ampersand

@CSSTokens("badge", "badge-alert", "metric-card")
enum DashboardTheme {
    enum Vars {
        static let surface = CSSVariable<CSSColor>("--dash-surface")
        static let ok = CSSVariable<CSSColor>("--dash-ok")
        static let warn = CSSVariable<CSSColor>("--dash-warn")
    }

    static let allTokens: [CSSClass] = [badge, badgeAlert, metricCard]

    static func compileBundle() -> AmpersandThemeBundle {
        AmpersandThemeBundle.compile(styleSheet, tokens: allTokens, compactClasses: true)
    }

    static var styleSheet: StyleSheet {
        StyleSheet {
            Layer(.tokens) {
                Rule(.root) {
                    set(Vars.surface, #cssColor("#161d26"))
                    set(Vars.ok, #cssColor("#2ec27e"))
                    set(Vars.warn, #cssColor("#f5a524"))
                }
            }
            Layer(.components) {
                Rule(badge) { background(Vars.ok) }
                Rule(badgeAlert) { background(Vars.warn) }
                Rule(metricCard) {
                    padding(1.rem)
                    background(Vars.surface)
                    fontFamily(.uiSans)
                }
            }
        }
    }
}
```

## Step 2 · Declare State & Formulas (Auto-Tracked)

Compose formulas with regular Swift operators (`+`, `-`, `*`, `==`, `!=`, `==~`, `!=~`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`) and string interpolation (`"\(openCount) open"`). Every `Derived` automatically tracks its upstream `Signal`s — you never hand-maintain a separate `ir.signals = [...]` array:

```swift
let openCount = Signal("openCount", initial: snapshot.openCount)
let doneCount = Signal("doneCount", initial: snapshot.doneCount)
let isWon = Signal("isWon", initial: false)
let total = Derived<Int>("total", openCount + doneCount)
let hasOpen = Derived<Bool>("hasOpen", openCount > 0)
let isZero = Derived<Bool>("isZero", openCount == 0)
let badgeText = Derived<String>("badgeText", hasOpen.when(then: "\(openCount) open", else: "All clear"))
```

`LiveToggle` accepts either a `Derived<Bool>`, a `Signal<Bool>` directly (`LiveToggle(when: isWon, toggle: BoardTheme.won)`), or any `LiveExpr`. Both `LiveText` and `ShellHole` conform to `HTMLInteractiveSafeView`, so they can be placed directly inside `<a>` links and `<button>` elements.

## Using Ampersand Inside Static `@Page` Routes (Automatic Bridge)

You do not need a separate server to add reactive widgets to a static `Esperluette` site. Drop `LiveText`, `LiveToggle`, `LiveList`, or `LiveDialog` directly inside any `@Page` view — `SiteBuilder` bridges the two automatically:

1. **Auto-collects `LiveIR`** during the page probe pass (zero manual `LiveIR` duplication).
2. **Auto-preserves dynamic CSS classes** (`liveIR.dynamicClasses`) inside `AemiCSSOptimizer` so reactive classes toggled at runtime are never pruned or renamed.
3. **Auto-compiles & emits `/assets/amp.<hash>.js`** (tree-shaken to only the slices that page uses, auto-booting `globalThis.__amp = boot()` so custom WASM or page controllers can call `window.__amp.set(...)`).
4. **Route-scopes CSP:** injects `<script type="module" src="/assets/amp.<hash>.js">` and adds `script-src 'self'` **strictly for that route** while every static sibling page remains `script-src 'none'`.

## Step 3 · Render Typed HTML (`AmpersandDocument.render`)

Drop `LiveText`, `LiveToggle`, and `LiveButton` straight into your `EsperluetteHTML` tree:

```swift
let page = AmpersandDocument.render(
    title: "Live Board",
    theme: theme,
    cssPath: cssPath,
    modulePath: "/assets/js/board-app.js",
    entityGraph: graph,
    hotReload: isDev,
    collectIR: isBootPass
) {
    div(classes: [DashboardTheme.metricCard]) {
        LiveToggle(
            when: hasOpen,
            toggle: DashboardTheme.badgeAlert,
            initial: snapshot.openCount > 0,
            tag: "span",
            classes: [DashboardTheme.badge]
        ) {
            LiveText(badgeText, initial: "\(snapshot.openCount) open")
        }

        LiveText(total, initial: "\(snapshot.tasks.count)", tag: "strong")

        LiveButton("Clear", id: "clear-open", onClick: .setSignal(id: "openCount", value: .int(0)))
    }
}
```

- **`collectIR: true`** (default, called once at startup) collects `page.ir` so `AmpersandCompiler.compile(page.ir, classMap: theme.classMap)` generates your client JS once and caches it in memory.
- **`collectIR: false`** (on live `GET /` requests) skips IR merging completely and streams straight into UTF-8 bytes — reaching **20,359 req/s (`1.64 ms` p99)** in release mode.

## Step 4 · Hot Reload in Dev Mode (`AmpersandHotReload` + `esperluette dev --live`)

Ampersand includes a built-in Server-Sent Events (SSE) hot-reload hub (`AmpersandHotReload`) that stays strictly CSP-compliant (authorized by its exact SHA-256 hash `AmpersandHotReload.clientScriptCSPHash`):

1. Mount `Route.get("/__amp_hmr") { _, _, _ in await hotReload.streamResponse() }` on your router.
2. Pass `hotReload: isDev` to `AmpersandDocument.render(...)` and `AmpersandStream.strictCSP(..., hotReload: isDev)`.
3. Run your server with the bundled CLI watcher:

```sh
esperluette dev --live --target App --port 8080
```

- **Swift changes:** `esperluette dev --live` runs an incremental `swift build --product App`, restarts the server with a new `bootID`, and every open browser tab reconnects to `/__amp_hmr` and refreshes automatically.
- **Live CSS HMR:** calling `await hotReload.notifyCSSUpdate()` swaps `<link rel="stylesheet">` in place with zero page reload, preserving live form inputs and client signals.

See the complete runnable project in [`Examples/06-ampersand-live-board`](https://github.com/g-cqd/Esperluette/tree/main/Examples/06-ampersand-live-board), and measured comparisons against React + Vite, MERN, and Qwik in **Guide 10**.
