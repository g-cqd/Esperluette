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

## Persistent Multi-Page Shells, Forms & Overlays

For complex multi-page apps with a persistent sidebar, topbar, or live WebSocket room:

- **`AmpersandShell` + `rawHoles` + `AmpersandDocument.renderFragment`:** pre-compile the persistent workspace chrome once at startup around `ShellHole("outlet")`, then splice per-request HTML fragments (`rawHoles: ["outlet": fragment]`) and HTML-escaped per-user strings (`holes:`) with zero shell re-rendering overhead (`16,780 req/s` on SQLite-backed routes).
- **`LiveForm` & `AmpersandValidator`:** declarative single-step or multi-step HTML5 JSON `<form>` with shared server-side `AmpersandFieldRule` validation, `422` `unprocessableResponse()` JSON payloads, and automatic error/status banner binding (`data-es-err-banner`, `data-es-step`, `data-es-step-next`).
- **`LiveDialog`, `LivePopover` & `LiveCommandPalette`:** native `<dialog>` modals (with `Escape` + backdrop dismiss), zero-JS W3C Popover API containers, and a `⌘K`/`Ctrl+K` fuzzy-filtered command palette.
- **`LiveVirtualList` (Windowed Server Paging) & `LiveTable` (with `TableOverflowMode`):** `mountVirtualList` supports both in-memory arrays (`getRow`) and server-paginated SQLite tables (`fetchRange(offset, limit)` + LRU `pageSize`/`maxPages` cache) so 50,000+ rows render in `0.3 ms` p50 with `~3 MB` browser heap and zero multi-MB JSON dumps. `LiveTable` defaults to `overflow: .scroll` (keyboard-accessible `.es-table-scroll`), and supports `density: .compact`, `striped: true`, `stickyHeader: true`, and zero-JS `overflow: .switchable(id:)` (Scroll / Wide / Fit):

```swift
LiveTable(
    id: "tasks-table",
    signal: "tasksList",
    key: "id",
    of: TaskProjection.self,
    searchFields: ["id", "title", "status"],
    columns: [
        LiveTableColumn("id", \TaskProjection.id, header: "ID"),
        LiveTableColumn("title", \TaskProjection.title, header: "Task"),
        LiveTableColumn("status", \TaskProjection.status, header: "Status")
    ],
    overflow: .switchable(id: "live-board", defaultMode: .scroll),
    density: .compact,
    striped: true
)
```

## Tree-Shaken Browser Kernel Helpers (`AmpersandKernel.Features`)

`AmpersandCompiler.compile(..., bundleKernel: true, extraFeatures: ...)` bundles **only** the slices each page actually uses (keeping counter pages at `1.5 KB` gz and task boards at `4.1 KB` gz, zero `innerHTML`, Trusted-Types clean):

| Feature Slice | Exports | What It Does |
| --- | --- | --- |
| *(core)* | `signal`, `computed`, `effect`, `batch`, `createRuntime` | Glitch-free push-pull DAG and DOM text/attr/class bindings |
| `.lists` | `reconcileKeyed`, `bindListFast` | Keyed LIS DOM list updater with `DocumentFragment` mount & `moveBefore()` |
| `.virtualList` | `mountVirtualList`, `bindVirtualList` | Recycled-DOM $O(\text{viewport})$ list with optional LRU `fetchRange(offset, limit)` paging |
| `.table` | `bindTable` | Zero-custom-JS search, facet filter, sort, and pagination for `LiveTable` |
| `.dialogs` | *(delegated)* | Native `<dialog>` open/close/backdrop click delegation for `LiveDialog` |
| `.streaming` | `swapStreamingSlots` | Adopts out-of-order `<template data-es-slot>` streaming SSR chunks |
| `.router` | `createRouter`, `parseServerFragment` | Soft SPA navigation (`a[data-es-nav]`, `popstate`) via audited `esperluette` Trusted Types policy — preserves persistent WebSockets |
| `.urlSync` | `rt.syncURL` | Bidirectional `Signal` ↔ `URLSearchParams` + `popstate` synchronization |
| `.forms` | `mountForms` | Multi-step HTML5 constraint validation, JSON `POST`, and `422`/`403` error banner binding |
| `.dragDrop` | `bindDragDrop` | Document-delegated HTML5 Drag-and-Drop (`data-es-drag-id` → `data-es-drop-zone`) |
| `.commandPalette` | `mountCommandPalette` | `⌘K`/`Ctrl+K` fuzzy filter and arrow-key navigation for `LiveCommandPalette` |
| `.wsSync` | `connectWS`, `optimisticUpdate` | Auto-reconnecting WebSocket client and optimistic list mutation with automatic rollback on non-2xx |
| `.workers` | `createTrustedWorker`, `observeCanvasResize` | Trusted-Types Web Workers under `/assets/js/` and Retina `OffscreenCanvas` resize observer |
| `.stateReader` | `readInitialState` | Parses `<script type="application/json" id="__es_state">` |
