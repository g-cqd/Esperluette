---
title: "Ampersand: Signals, Derived State & DOM Bindings"
summary: "Opt-in tierless reactivity in Swift: push-pull reactive DAGs, Signal/Derived operators, AmpersandThemeBundle, and ReactiveJSCompiler."
order: 7
category: "Ampersand"
---
Static HTML is ideal for documents that change only when you publish. It stops being enough when a user types into a live filter, clicks a toggle, or watches market prices update dozens of times per second.

**`Ampersand`** is Esperluette's opt-in reactive companion library. It lets you stay in one Swift codebase — writing typed `EsperluetteHTML` views, typed `AemiCSS` styles, and typed reactive state together — while the server renders real HTML on the first response and compiles only the exact client bindings your view actually uses into a tiny, zero-`innerHTML` ES module backed by a ~3.8 KB gzipped kernel (`es-kernel.js`).

> **Zero tax on static sites:** `Esperluette` does not re-export `Ampersand`. Static sites that import only `Esperluette` continue to ship `0 B` of JavaScript.

## Adding `Ampersand` to `Package.swift`

Add `.product(name: "Ampersand", package: "Esperluette")` alongside `Esperluette` (or `EsperluetteHTML`) and `AemiHTTP` when serving live requests:

```swift
dependencies: [
    .product(name: "Ampersand", package: "Esperluette"),
    .product(name: "Esperluette", package: "Esperluette"),
    .product(name: "HTTPCore", package: "AemiHTTP"),
    .product(name: "HTTPServer", package: "AemiHTTP"),
    .product(name: "HTTPTransport", package: "AemiHTTP")
]
```

## Mental Model: Push-Pull Signals & Glitch-Free DAGs

Before writing code, it helps to understand **why** Ampersand uses a *push-pull reactive graph* instead of re-rendering whole HTML trees (Virtual DOM) or wiring manual `addEventListener` callbacks everywhere.

Suppose a dashboard tracks three values:

- `availCash` (mutable **Signal**)
- `markPrice` (mutable **Signal**)
- `totalEquity = availCash + baseUnits * markPrice` (**Derived**)
- `totalPnL = totalEquity - initialEquity` (**Derived**)

If both `availCash` and `markPrice` change inside one transaction (`rt.batch { ... }`), a naive observer pattern recalculates `totalEquity` twice and briefly displays an impossible intermediate number (a **diamond glitch**).

Ampersand's `es-kernel.js` prevents this with a 3-state (`CLEAN` / `CHECK` / `DIRTY`) push-pull directed acyclic graph (DAG):

1. **Push phase:** changing a signal marks its direct dependents `DIRTY` and deeper dependents `CHECK` without computing anything yet.
2. **Pull phase:** when the batch ends, only the DOM bindings that are actually mounted pull their values; if a derived node's inputs ended up unchanged, downstream effects do not run at all.
3. **Surgical DOM updates:** updating a text node sets `el.textContent = ...`, and updating a class calls `el.classList.toggle(cls, active)`. Nothing parses HTML strings or diffs untouched subtrees.

## Step 1 · Compile Your Theme Once (`AmpersandThemeBundle`)

In a live web server handling thousands of requests per second, you never want to re-optimize CSS on every request — and you must guarantee that the compacted CSS class names in `/assets/css/app.css`, server-rendered HTML, and compiled client JavaScript are **always identical**.

`AmpersandThemeBundle.compile` runs `AemiCSSOptimizer` **once at server startup** and caches the compiled bytes, SHA-256 hash prefix, and `classMap`:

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

Ampersand also adds concise `AemiCSS` shorthands for dense layouts: `.fr(1)`, `.px(310)`, `.rem(18)` on `CSSLayoutValue.GridTrack` and `.uiSans` / `.uiMono` on `CSSTypographyValue.FontFamily`.

## Step 2 · Declare Typed `Signal<T>` & `Derived<T>` State

`Signal<Value>` encodes its initial value canonically via `AemiJSON` and carries a phantom Swift type so signal references compose using natural Swift operators (`+`, `-`, `*`, `==~`, `!=~`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, and `.when(then:else:)`):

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

Notice `==~` and `!=~` emit JavaScript strict equality (`===` and `!==`) without colliding with Swift's `Equatable` conformance on `ReactiveExpr`.

## Step 3 · Render Typed Views & Collect IR Automatically

Every reactive view writes valid SSR HTML for immediate first paint **and** bubbles its binding up the view tree through `ReactiveIRPreferenceKey`:

- **`ReactiveText`**: conforms to `HTMLPhrasingView`, renders `<span data-es-b="...">` (or any custom `tag: "strong"`, with optional compacted `classes: [CSSClass]`), and registers a `textContent` binding.
- **`ReactiveClassToggle`**: wraps child views, toggles a `CSSClass` when `when` is true, and **mechanically adds `toggledClass` to `ReactiveIRModule.dynamicClasses`** so `AemiCSSOptimizer` never prunes a class that is only added on the client.
- **`ReactiveActionTrigger`**: attaches `data-es-on-<event>="<handlerID>"` for **O(1) document-level event delegation** (zero per-element `addEventListener` loops on boot).

`AmpersandDocument.render` runs the view tree with `theme.classMap`, extracts `rendered.ir`, and outputs the complete HTML5 prefix ready for streaming:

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

## Step 4 · Compile the Client ES Module (`ReactiveJSCompiler`)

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

`compiled` gives you:

- `compiled.javascript` — deterministic ES module exporting `boot(ctx = {})`, using compacted class names and **zero** `innerHTML`, `outerHTML`, or `eval`.
- `compiled.sriIntegrity` (`"sha256-..."`) and `compiled.cspHash` (`"'sha256-...'"`) for strict integrity checks.
- `compiled.contentHashPrefix` for cache-busted filenames.

On the browser side, calling `const rt = boot()` starts the reactive graph and returns `{ get, set, batch, destroy }`. See the complete working project in [`Examples/06-ampersand-reactive`](https://github.com/g-cqd/Esperluette/tree/main/Examples/06-ampersand-reactive).
