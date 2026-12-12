---
title: "Lists, Safe Hydration & Streaming HTML"
summary: "Updating lists without innerHTML (ReactiveForEach), safe server-to-client DTOs (ClientProjection), and streaming slow sections (ReactiveStreamingSSR)."
order: 8
category: "Ampersand"
---
Once a live page renders lists of records or queries a slow database, three practical problems come up right away:

1. **Lists:** replacing a list with `innerHTML` breaks keyboard focus, wipes scroll/animation state, and violates Trusted Types security.
2. **Sending initial data:** passing raw database structs to the browser makes it far too easy to leak private fields (hashes, internal notes, pricing margins).
3. **Slow server queries:** waiting for every query before sending the first byte of HTML leaves visitors staring at a blank screen.

Ampersand gives you one direct Swift tool for each problem.

## Live Lists (`ReactiveForEach`)

`ReactiveForEach` lets you describe one row in typed `EsperluetteHTML` and declare which object field fills each slot. The server emits an empty `<div id="...">` container plus an inert `<template id="...">` row skeleton; when the browser runs `rt.set("tasksList", nextTasks)`, `es-kernel.js` clones new rows from `<template>` and moves only the rows that actually changed order — never touching `innerHTML`.

Any conditional CSS class in `classWhenEq` is automatically rescued so `AemiCSSOptimizer` never strips it in release builds:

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

In the browser, updating the whole list is one line:

```javascript
rt.set("tasksList", nextTasks);
```

> **Under the hood:** `es-kernel.js` reconciles keyed rows using an $O(n \log n)$ Longest Increasing Subsequence (LIS) pass and W3C `moveBefore()` (with `insertBefore` fallback), preserving active focus and CSS transitions.

## Safe Server→Browser Data (`ClientProjection` + `NormalizedEntityGraph`)

Server records often contain private fields you never want in page HTML. Ampersand draws a hard compile-time line using `ClientProjection`:

```swift
// Server-only model: does NOT conform to ClientProjection.
struct InternalTaskRecord: Sendable {
    let id: String
    let title: String
    let internalAuditNote: String

    func toClientProjection() -> TaskProjection {
        TaskProjection(id: id, title: title)
    }
}

// Explicitly projected DTO allowed into page HTML:
struct TaskProjection: ClientProjection {
    static var entityTypeName: String { "Task" }
    var entityID: String { id }

    let id: String
    let title: String
}
```

Trying `try graph.insert(internalRecord)` fails to compile. Valid projections are deduplicated by `(entityTypeName, entityID)` into one `<script type="application/json" id="__es_state">` block, escaped against `</script>` and `<!--` breakouts via `AemiHTML.HTMLScriptEscape`:

```swift
var graph = NormalizedEntityGraph()
try graph.insert(contentsOf: projectedTasks)
try graph.setRoot("workspaceID", value: "demo-workspace")
```

Because `type="application/json"` is non-executable data, it needs zero `script-src` permission and is read on the client via `readInitialState()`.

## Streaming Slow Sections (`ReactiveStreamingSSR` + `AmpersandHTTP`)

Instead of holding back the whole page while a slow audit or analytics query finishes, render a placeholder in your layout:

```swift
div(classes: [BoardTheme.boardStream], .data("es-placeholder", "audit-banner")) {
    "Checking server status..."
}
```

Then stream the document from your `AemiHTTP` route handler:

```swift
let auditSlot = ReactiveStreamingSSR.AsyncSlot(id: "audit-banner") {
    let report = await auditService.runCheck()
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

1. **Instant first paint:** the browser receives `<head>`, CSS, layout, and `__es_state` immediately (`~1–3 ms` locally).
2. **Concurrent slots:** every `AsyncSlot` runs in parallel in a Swift `TaskGroup` and streams `<template data-es-slot="...">` chunks as soon as each resolves, swapping placeholders via `document.adoptNode` (zero `innerHTML`, authorized by the single SHA-256 hash `slotSwapCSPHash`).
3. **Consistent HTTP headers (`AmpersandHTTP`):** serve CSS/JS with `AmpersandHTTP.asset(...)` (automatically setting `nosniff`, `CORP: same-origin`, and optional `COEP: require-corp` when `crossOriginIsolated` is on), and build Foundation-free API handlers with `AmpersandHTTP.json`, `.error`, `.header`, and `.queryParameters`.

## Browser Kernel Helpers (`es-kernel.js`)

`ReactiveKernelRuntime.source` (`3.7 KB` gzipped, zero dependencies, Trusted-Types clean) exports:

| Export | What It Does |
| --- | --- |
| `signal`, `computed`, `effect`, `batch` | Low-level state, formulas, side effects, and batched updates |
| `createRuntime` | Runtime called by `ReactiveJSCompiler`'s generated `boot(ctx)` |
| `reconcileKeyed` | Keyed DOM list updater using `moveBefore()` |
| `mountVirtualList` | Viewport-windowed list renderer for 10,000+ rows |
| `readInitialState` | Reads `<script type="application/json" id="__es_state">` |
| `swapStreamingSlots` | Swaps any already-flushed `<template data-es-slot>` chunks |
| `createTrustedWorker` | Creates Web Workers under `/assets/js/` via the `esperluette` Trusted Types policy |
| `observeCanvasResize` | Forwards Retina DPR resize events to an `OffscreenCanvas` worker |
