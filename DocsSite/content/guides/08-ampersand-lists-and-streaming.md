---
title: "Live Lists, Safe Hydration & Streaming HTML"
summary: "KeyPath-checked LiveList without innerHTML, compile-time ClientProjection DTOs, fast AmpersandStream responses, and es-kernel.js helpers."
order: 8
category: "Ampersand"
---
Once a live page renders lists of records or queries a slow database, three practical problems come up right away:

1. **Lists:** rebuilding HTML with `innerHTML` breaks keyboard focus, wipes scroll/animation state, and violates Trusted Types security.
2. **Initial data:** passing raw database structs to the browser makes it too easy to leak private fields (hashes, internal notes, pricing margins).
3. **Slow queries:** waiting for every query before sending the first byte of HTML leaves visitors staring at a blank screen.

Ampersand gives you one direct Swift tool for each problem.

## Single-Definition Keyed Lists (`LiveList`)

With `LiveList`, you write the row layout **once** using a `KeyPath`-checked `LiveRow<Item>` builder. Misspelling a property name fails at compile time. `LiveList` automatically emits the `<div id="...">` container, the inert `<template>` row skeleton, every runtime slot, the delegated click handler, and rescues every conditional `AemiCSS` class in `when:` so release optimization never prunes it:

```swift
LiveList("tasksList", hostID: "task-list", key: "id", of: TaskProjection.self) { row in
    div(classes: [BoardTheme.boardRow]) {
        row.text("id", \.id)
        row.text("title", \.title)
        row.pill(
            "status",
            \.status,
            classes: [BoardTheme.boardPill],
            when: ["DONE": BoardTheme.boardPillDone, "OPEN": BoardTheme.boardPillOpen]
        )
        row.actionButton("Toggle", action: "toggleTask", id: "id", \.id, classes: [BoardTheme.boardBtn])
    }
}
```

In the browser, updating the whole list is one line:

```javascript
rt.set("tasksList", nextTasks);
```

> **Under the hood:** On initial mount, `es-kernel.js` batch-inserts cloned `<template>` rows via a single `DocumentFragment`. On updates, it caches each row's slot DOM nodes (`__esSlots`) and reconciles order with an $O(n \log n)$ Keyed Longest Increasing Subsequence (LIS) pass + W3C `moveBefore()`, preserving active focus and CSS transitions with zero `innerHTML`.

## Safe Server→Browser Data (`ClientProjection` + `NormalizedEntityGraph`)

Server records often contain private fields you never want inside page HTML. Ampersand enforces a compile-time boundary with `ClientProjection`:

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

// Client-safe DTO permitted inside page HTML:
struct TaskProjection: ClientProjection {
    static var entityTypeName: String { "Task" }
    var entityID: String { id }

    let id: String
    let title: String
}
```

Trying `try graph.insert(internalRecord)` fails to compile. Valid projections are deduplicated by `(entityTypeName, entityID)` into one `<script type="application/json" id="__es_state">` block, escaped against `</script>` and `<!--` breakouts via `AemiHTML.HTMLScriptEscape` and written straight into UTF-8 bytes (`appendScriptTagBytes`):

```swift
var graph = NormalizedEntityGraph()
try graph.insert(contentsOf: projectedTasks)
try graph.setRoot("workspaceID", value: "demo-workspace")
```

Because `type="application/json"` is non-executable data, it needs zero `script-src` permission and is read on the client via `readInitialState()`.

## Fast Responses & Streaming Slow Sections (`AmpersandStream`)

Pre-build immutable security headers **once at server startup**:

```swift
let csp = AmpersandStream.strictCSP(scriptHashes: [AmpersandStream.slotSwapCSPHash], hotReload: isDev)
let docHeaders = AmpersandStream.documentHeaders(cspHeader: csp, crossOriginIsolated: false)
```

- **Fast non-streaming route:** return `AmpersandDocument.response(shellBytes: page.shellBytes, headers: docHeaders)` for a single contiguous `[UInt8]` HTTP body (`20,359 req/s`, `1.64 ms` p99).
- **Streaming route with slow queries:** place a lightweight placeholder in your page:

```swift
div(classes: [BoardTheme.boardStream], .data("es-placeholder", "audit-banner")) {
    "Checking server status..."
}
```

Then return `AmpersandStream.streamDocument(...)`:

```swift
let auditSlot = AmpersandStream.AsyncSlot(id: "audit-banner") {
    let report = await auditService.runCheck()
    return "<p>Verified: \(report.summary)</p>"
}
return AmpersandStream.streamDocument(shellBytes: page.shellBytes, slots: [auditSlot], headers: docHeaders)
```

1. **Instant first paint:** the browser receives `<head>`, CSS, layout, and `__es_state` right away (`~0.9 ms` p50).
2. **Concurrent slots:** every `AsyncSlot` runs in parallel in a Swift `TaskGroup` and streams `<template data-es-slot="...">` chunks as soon as each resolves, swapping placeholders via `document.adoptNode` (zero `innerHTML`, authorized by `slotSwapCSPHash`).
3. **Consistent HTTP helpers (`AmpersandHTTP`):** serve CSS/JS with `AmpersandHTTP.asset(...)` (automatically setting `nosniff`, `CORP: same-origin`, and optional `COEP: require-corp`), and build Foundation-free API handlers with `AmpersandHTTP.json`, `.error`, `.header`, and `.queryParameters`.

## Browser Kernel Helpers (`es-kernel.js`)

`AmpersandKernel.bytes` (`4.0 KB` gzipped, zero dependencies, Trusted-Types clean) exports:

| Export | What It Does |
| --- | --- |
| `signal`, `computed`, `effect`, `batch` | Low-level state, formulas, side effects, and batched updates |
| `createRuntime` | Runtime invoked by `AmpersandCompiler`'s generated `boot(ctx)` |
| `reconcileKeyed` | Keyed LIS DOM list updater with `DocumentFragment` mount & `moveBefore()` |
| `mountVirtualList` | Viewport-windowed list renderer for 10,000+ rows |
| `readInitialState` | Parses `<script type="application/json" id="__es_state">` |
| `swapStreamingSlots` | Swaps any already-flushed `<template data-es-slot>` chunks |
| `createTrustedWorker` | Instantiates Web Workers under `/assets/js/` via the `esperluette` Trusted Types policy |
| `observeCanvasResize` | Forwards Retina DPR resize events to an `OffscreenCanvas` worker |
