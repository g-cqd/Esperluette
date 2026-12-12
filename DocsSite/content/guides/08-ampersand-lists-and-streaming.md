---
title: "Lists, Entity Graphs & Streaming SSR"
summary: "Keyed-LIS ReactiveForEach lists, compile-time ClientProjection, NormalizedEntityGraph, out-of-order streaming SSR, and es-kernel.js helpers."
order: 8
category: "Ampersand"
---
Once a page moves past scalar counters into real data tables, live feeds, and slow database queries, three problems show up immediately:

1. **Lists:** rebuilding an entire `<ul>` or table with `innerHTML` destroys keyboard focus, text selection, CSS animations, and security (Trusted Types forbids `innerHTML`).
2. **Initial data hydration:** duplicating JSON inside `data-props="..."` attributes bloats HTML and makes it dangerously easy to accidentally leak private server fields to the browser.
3. **Slow server queries:** waiting for every database call before sending the first byte of HTML leaves the user staring at a blank screen.

Ampersand solves all three with typed Swift primitives.

## Keyed-LIS Lists (`ReactiveForEach`)

`ReactiveForEach` renders **both** the live host container (`<div id="...">`) and an inert HTML5 `<template id="...">` row skeleton using typed `EsperluetteHTML` views. At runtime, `es-kernel.js` clones rows from `<template>.content.cloneNode(true)` and reconciles array updates with an **$O(n \log n)$ Keyed Longest Increasing Subsequence (LIS)** algorithm using W3C `moveBefore()` (falling back to `insertBefore`): only elements that genuinely moved change position in the DOM, keeping focus and animations intact.

Each `ReactiveListBinding.FieldSlot` maps one field on each JS item object to a selector inside the cloned row — supporting `prefix`, `suffix`, `fixedDecimals`, `scale`, `datasetAttr`, and `classWhenEq` (whose `CSSClass` token is automatically rescued into `ReactiveIRModule.dynamicClasses`!):

```swift
ReactiveForEach(
    hostID: "task-list",
    templateID: "tpl-task-row",
    signalID: "tasksList",
    keyField: "id",
    slots: [
        .init(selector: "[data-f='id']", field: "id"),
        .init(selector: "[data-f='title']", field: "title"),
        .init(selector: "[data-f='status']", field: "status", classWhenEq: ("DONE", BoardTheme.boardPillDone)),
        .init(selector: "[data-f='status']", field: "status", classWhenEq: ("OPEN", BoardTheme.boardPillOpen)),
        .init(selector: "[data-toggle-id]", field: "id", datasetAttr: "toggleId")
    ]
) {
    div(classes: [BoardTheme.boardRow]) {
        span(.data("f", "id")) { "" }
        span(.data("f", "title")) { "" }
        span(classes: [BoardTheme.boardPill], .data("f", "status")) { "" }
        button(classes: [BoardTheme.boardBtn], .type("button"), .data("toggle-id", "")) { "Toggle" }
    }
}
```

In your client module, updating the entire list is a single signal write:

```javascript
rt.set("tasksList", nextTasks);
```

No manual `document.createElement`, no `innerHTML`, and no drift between Swift CSS tokens and client class names.

## Compile-Time Safe Hydration (`ClientProjection` + `NormalizedEntityGraph`)

Server models frequently carry secrets you never want inside page HTML: password hashes, internal clearing keys, billing margins, or private audit notes.

Ampersand enforces a strict **type boundary** with `ClientProjection`:

```swift
// Server-only model: intentionally does NOT conform to ClientProjection.
struct InternalTaskRecord: Sendable {
    let id: String
    let title: String
    let internalAuditNote: String

    func toClientProjection() -> TaskProjection {
        TaskProjection(id: id, title: title)
    }
}

// Explicitly projected DTO allowed onto the wire:
struct TaskProjection: ClientProjection {
    static var entityTypeName: String { "Task" }
    var entityID: String { id }

    let id: String
    let title: String
}
```

Attempting `try graph.insert(internalRecord)` fails to compile. Valid projections are deduplicated by `(entityTypeName, entityID)` into one `<script type="application/json" id="__es_state">` data island whose contents are escaped against `</script>` and `<!--` breakouts via `AemiHTML.HTMLScriptEscape`:

```swift
var graph = NormalizedEntityGraph()
try graph.insert(contentsOf: projectedTasks)
try graph.setRoot("workspaceID", value: "demo-workspace")
```

Because `type="application/json"` is non-executable data, it requires zero `script-src` permission and is read safely on the client with `readInitialState()` from `es-kernel.js`.

## Out-of-Order Streaming SSR (`ReactiveStreamingSSR` + `AmpersandHTTP`)

Instead of blocking the entire HTTP response while a slow analytics or audit query runs, put a lightweight placeholder inside your page:

```swift
div(classes: [BoardTheme.boardStream], .data("es-placeholder", "audit-banner")) {
    "Checking clearing invariants..."
}
```

Then return `ReactiveStreamingSSR.streamDocument(...)` from your `AemiHTTP` route handler:

```swift
let auditSlot = ReactiveStreamingSSR.AsyncSlot(id: "audit-banner") {
    let report = await clearingService.verifyInvariants()
    return "<p>Verified: \(report.summary)</p>"
}

let csp = ReactiveStreamingSSR.strictCSP(
    scriptHashes: [ReactiveStreamingSSR.slotSwapCSPHash]
)

return ReactiveStreamingSSR.streamDocument(
    shellBeforeBodyClose: rendered.shellBeforeBodyClose,
    slots: [auditSlot],
    cspHeader: csp,
    crossOriginIsolated: true
)
```

Here is what happens over the wire:

1. **Immediate shell flush (`< 5 ms` TTFB):** the browser receives `<head>`, stylesheet link, main layout, and `__es_state` right away and paints the UI immediately.
2. **Concurrent async slots:** all `AsyncSlot` closures execute in parallel inside a Swift `TaskGroup`. As each finishes — in whatever order it completes — the server streams `<template data-es-slot="audit-banner">...</template>` followed by `ReactiveStreamingSSR.slotSwapScript` (a 180-byte inline script authorized solely by its exact SHA-256 hash `slotSwapCSPHash`), which swaps the placeholder via `document.adoptNode` with zero `innerHTML`.
3. **Cross-origin isolation & asset helpers (`AmpersandHTTP`):** when `crossOriginIsolated: true` is enabled (required by Chrome and Safari for `SharedArrayBuffer` and high-resolution timers), serve JS/CSS assets with `AmpersandHTTP.asset(...)` so `COEP: require-corp`, `CORP: same-origin`, and `X-Content-Type-Options: nosniff` are set consistently. Use `AmpersandHTTP.json`, `AmpersandHTTP.error`, `AmpersandHTTP.header`, and `AmpersandHTTP.queryParameters` for concise, Foundation-free API handlers.

## Client Kernel Exports (`es-kernel.js`)

`ReactiveKernelRuntime.source` (~3.8 KB gzipped, zero dependencies, Trusted-Types clean) exports:

| Export | Purpose |
| --- | --- |
| `signal`, `computed`, `effect`, `batch` | Low-level 3-state push-pull reactive primitives |
| `createRuntime` | Runtime invoked by `ReactiveJSCompiler`'s generated `boot(ctx)` |
| `reconcileKeyed` | $O(n \log n)$ Keyed LIS DOM reconciler with `moveBefore()` |
| `mountVirtualList` | $O(\text{viewport})$ virtualized list controller for 10,000+ rows |
| `readInitialState` | Parses `<script type="application/json" id="__es_state">` safely |
| `swapStreamingSlots` | Adopts any already-flushed `<template data-es-slot>` chunks |
| `createTrustedWorker` | Instantiates Dedicated Workers under `/assets/js/` via the `esperluette` Trusted Types policy |
| `observeCanvasResize` | `ResizeObserver` helper forwarding Retina DPR resize messages to an `OffscreenCanvas` worker |
