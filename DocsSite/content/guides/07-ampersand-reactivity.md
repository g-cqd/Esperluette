---
title: "Ampersand: Live State, Formulas & DOM Updates"
summary: "How Ampersand adds live client updates in Swift with Signal, Derived, typed HTML views, and a 3.7 KB kernel."
order: 7
category: "Ampersand"
---
Static HTML works great for pages that only change when you publish. It stops being enough when a user filters a table, clicks a toggle, or watches live numbers change on screen.

**`Ampersand`** is Esperluette's opt-in companion for **live pages**. You keep writing ordinary typed Swift (`EsperluetteHTML` + `AemiCSS`). On the first request, your Swift server sends real HTML so the page appears right away; alongside it, Ampersand compiles only the exact live updates your view declared into a small JavaScript module backed by a **3.7 KB gzipped** kernel (`es-kernel.js`).

No Node.js, no `node_modules`, no Vite or Webpack config, and no `innerHTML`.

> **Zero cost for static sites:** `Esperluette` does not re-export `Ampersand`. If you only import `Esperluette`, you still ship `0 B` of JavaScript.

## Adding `Ampersand` to `Package.swift`

Add `.product(name: "Ampersand", package: "Esperluette")` only to targets that serve live pages:

```swift
dependencies: [
    .product(name: "Ampersand", package: "Esperluette"),
    .product(name: "Esperluette", package: "Esperluette"),
    .product(name: "HTTPCore", package: "AemiHTTP"),
    .product(name: "HTTPServer", package: "AemiHTTP"),
    .product(name: "HTTPTransport", package: "AemiHTTP")
]
```

## The Whole Mental Model in 4 Pieces

You only need four concepts to build a live page with Ampersand:

1. **`Signal<T>`** — a piece of mutable state in the browser (like `openCount` or `price`).
2. **`Derived<T>`** — a formula computed from signals (like `total = openCount + doneCount`). It updates automatically when its inputs change.
3. **Live Views (`ReactiveText`, `ReactiveClassToggle`, `ReactiveActionTrigger`, `ReactiveForEach`)** — normal `EsperluetteHTML` views that render initial HTML on the server and tell Ampersand which text, CSS class, click handler, or list row should update in the browser.
4. **`AmpersandDocument.render` + `ReactiveJSCompiler.compile`** — renders the HTML and generates the tiny client JS module for you.

## Step 1 · Compile Your CSS Once (`AmpersandThemeBundle`)

A live server handles thousands of requests per second, so you compile and compact your `AemiCSS` stylesheet **once when the server boots**. `AmpersandThemeBundle` caches the CSS bytes and `classMap` so the stylesheet, server HTML, and compiled client JS always use the exact same compacted class names:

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

Ampersand also adds short `AemiCSS` helpers for app layouts: `.fr(1)`, `.px(310)`, `.rem(18)` on `CSSLayoutValue.GridTrack`, and `.uiSans` / `.uiMono` on `CSSTypographyValue.FontFamily`.

## Step 2 · Declare State (`Signal`) & Formulas (`Derived`)

Compose formulas using regular Swift operators (`+`, `-`, `*`, `==~`, `!=~`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, and `.when(then:else:)`):

```swift
let openCount = Signal<Int>("openCount", initial: 2)
let doneCount = Signal<Int>("doneCount", initial: 1)

let totalCount = Derived<Int>("totalCount", openCount + doneCount)
let hasOpenWork = Derived<Bool>("hasOpenWork", openCount.expr > .int(0))
let statusLabel = Derived<String>(
    "statusLabel",
    hasOpenWork.expr.when(
        then: .concat([openCount.expr, .string(" open")]),
        else: .string("All clear")
    )
)
```

(`==~` and `!=~` emit JavaScript strict `===` / `!==` without colliding with Swift's `Equatable`.)

## Step 3 · Render the Page (`AmpersandDocument.render`)

Write your HTML with `EsperluetteHTML` and drop live views directly where values change:

- **`ReactiveText`** — updates one element's `textContent` (conforms to `HTMLPhrasingView`, accepts `tag:` and compacted `classes:`).
- **`ReactiveClassToggle`** — toggles a `CSSClass` when `when` is true, and automatically registers that class in `dynamicClasses` so `AemiCSSOptimizer` never prunes a class that starts off-screen.
- **`ReactiveActionTrigger`** — binds a click/input event through a single document-level listener (`data-es-on-<event>`).

```swift
let rendered = AmpersandDocument.render(
    title: "Live Board",
    theme: theme,
    cssPath: "/assets/css/board.\(theme.sha256HexPrefix).css",
    modulePath: "/assets/js/board-app.js",
    entityGraph: graph
) {
    div(classes: [DashboardTheme.metricCard]) {
        ReactiveClassToggle(
            id: "status-badge",
            tag: "span",
            baseClasses: [DashboardTheme.badge],
            toggle: DashboardTheme.badgeAlert,
            initialActive: true,
            when: hasOpenWork.expr
        ) {
            ReactiveText(id: "status-label", initial: "2 open", expr: statusLabel.expr)
        }

        ReactiveText(id: "metric-total", initial: "3", expr: totalCount.expr, tag: "strong")

        ReactiveActionTrigger(
            tag: "button",
            handler: ReactiveDelegatedHandler(
                handlerID: "clear-open",
                event: "click",
                body: .setSignal(id: "openCount", value: .int(0))
            ),
            attributes: [("type", "button")]
        ) {
            Text("Mark All Done")
        }
    }
}
```

## Step 4 · Compile the Client Module (`ReactiveJSCompiler`)

Attach your `signals` and `derived` declarations to `rendered.ir` and compile with `theme.classMap`:

```swift
var ir = rendered.ir
ir.signals = [openCount.decl, doneCount.decl]
ir.derived = [totalCount.decl, hasOpenWork.decl, statusLabel.decl]

let compiled = ReactiveJSCompiler.compile(
    ir,
    classMap: theme.classMap,
    kernelImportPath: "/assets/js/es-kernel.js"
)
```

`compiled.javascript` exports `boot(ctx = {})` (returning `{ get, set, batch, destroy }`), along with `compiled.sriIntegrity` (`"sha256-..."`) and `compiled.cspHash`.

> **Under the hood — why updates stay fast and consistent:** Instead of diffing a full Virtual DOM tree on every click, `es-kernel.js` tracks dependencies in a 3-state (`CLEAN` / `CHECK` / `DIRTY`) push-pull graph. Changing multiple signals inside `rt.batch(() => { ... })` recalculates each formula at most once (zero intermediate "glitches") and updates only the exact `textContent` or `classList` affected.

See the complete runnable app in [`Examples/06-ampersand-reactive`](https://github.com/g-cqd/Esperluette/tree/main/Examples/06-ampersand-reactive), or check real numbers against React + Vite, MERN, and Qwik in **Guide 10 (Comparisons & Benchmarks)**.
