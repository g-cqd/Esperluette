# Esperluette & Ampersand Benchmarks

Reproducible, head-to-head benchmark suites comparing **Esperluette** (`0 B` JS static) and **Ampersand** (opt-in live UI, streaming SSR, offline HLC sync, virtual lists) against **React 19 + Vite 6**, **MERN (Node 26 + Express 5 + React 19)**, **Bun 1.4 + Express 5**, **Qwik 1.12**, **TanStack Table v8**, and **TanStack Virtual v3**.

Every suite uses `bun` and Headless Chrome (Canary or stable) to verify **functional and visual parity** alongside wire sizes, server throughput, memory (RSS), browser heap, and synchronous forced-layout timings.

## Suites

| Suite | Workload | Baselines | Run Command |
| --- | --- | --- | --- |
| **`01-task-board-ssr`** | Task Board SSR + 200-row keyed list mount & reverse | React 19 + Vite 6, Qwik 1.12 + Vite 6, Node 26 MERN SSR, Bun 1.4 Express + React SSR | `bun Benchmarks/01-task-board-ssr/run.mjs` |
| **`02-shadcn-tasks`** | Real third-party **`shadcn/ui` v4 Tasks** app (100 upstream tasks, faceted search/filters, sorting, pagination, column toggles, modals) | React 19 + `@tanstack/react-table` v8 + `lucide-react` + `zod` + Vite 6 | `bun Benchmarks/02-shadcn-tasks/run.mjs` |
| **`03-async-streaming`** | 5 staggered async backend queries (`25 / 90 / 180 / 320 / 480 ms`) under **200 & 500 concurrent streams** + Chrome progressive slot paint | Node 26 + Express 5 + React 19 `renderToPipeableStream` (`<Suspense>`) & Blocking MERN `renderToString` | `bun Benchmarks/03-async-streaming/run.mjs` |
| **`04-virtual-list-100k`** | **100,000-row** virtualized list (`3,600,000 px` virtual height), 60-step full sweep with forced layout | React 19 + `@tanstack/react-virtual` v3 + Vite 6 | `bun Benchmarks/04-virtual-list-100k/run.mjs` |
| **`05-offline-sync-soak`** | Real Chrome `offline: true` IndexedDB queue + concurrent Peer B writes + HLC merge, plus **20 slow-reading 3G consumers** alongside 100 healthy streams | `Ampersand` `OptimisticRebaseEngine` + `AemiHTTP` `HTTPServer` | `bun Benchmarks/05-offline-sync-soak/run.mjs` |

Run all suites together (or pass suite numbers):

```sh
bun Benchmarks/run-all.mjs            # Run all 5 suites
bun Benchmarks/run-all.mjs 02 03 04   # Run selected suites
```

---

## Reference Results (Apple M3 · 16 GB RAM · macOS 27.2.1 · Swift 6.4.2 Release · Node 26.13 · Bun 1.4.4)

### Suite 01 · Task Board SSR & 200-Row Keyed List

| Metric | Ampersand (`06` Release) | React 19 + Vite 6 | Qwik 1.12 + Vite 6 | Node 26 MERN SSR | Bun 1.4 + Express 5 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Browser JS (gzip) | **`5.0 KB`** | `69.4 KB` *(14×)* | `1.6 KB` init / `24.2 KB` total | `69.4 KB` | `69.4 KB` |
| Server `GET /` (1k req, c=16) | **`20,359 req/s`** *(p99 `1.64 ms`)* | SPA only | SPA only | `11,484 req/s` *(p99 `4.34 ms`)* | `18,725 req/s` *(p99 `2.97 ms`)* |
| Streaming `GET /stream` | **`17,187 req/s`** *(p99 `2.11 ms`)* | — | — | — | — |
| Server RAM (RSS) | **`13.7 MB`** | — | — | `86.8 MB` *(6.3×)* | `94.1 MB` *(6.9×)* |
| Chrome 200-row sync mount / reverse | `5.9 ms` / **`5.3 ms`** | **`4.0 ms`** / `5.9 ms` | — | — | — |
| Browser JS Heap (200 rows) | **`0.96 MB`** | `2.35 MB` *(2.4×)* | — | — | — |

### Suite 02 · Third-Party `shadcn/ui` v4 Tasks (100 Upstream Tasks)

| Metric | Original `shadcn/ui` (React + TanStack + Lucide + Zod) | **Ampersand Reimplementation** | Difference |
| --- | ---: | ---: | --- |
| Browser JS (gzip) | `105.0 KB` | **`7.9 KB`** | **13.3× smaller** |
| Browser CSS (gzip) | `1.7 KB` | **`1.2 KB`** | **1.4× smaller** |
| Cold FCP / DCL | `172 ms` / `51 ms` | **`72 ms`** / **`33.6 ms`** | **2.4× faster FCP** |
| Browser JS Heap | `9.10 MB` | **`0.88 MB`** | **10.3× less heap** |
| Search / Facet filter / 50-row sort | `1.7 ms` / `1.3 ms` / `8.4 ms` | **`0.9 ms`** / **`0.8 ms`** / **`5.6 ms`** | **1.5×–1.9× faster** |
| Computed style parity (`tableLayout`, `thWidths`, borders, shadows) | Baseline | **`EXACT MATCH: true`** | Pixel-identical |
| Dependencies on disk | `76.2 MB` (`6,585` files) | **`9.56 MB`** stripped single binary | **8× smaller** |

### Suite 03 · Async-Heavy Multi-Query Streaming (5 Staggered Queries: 25–480 ms)

| Workload | Metric | **Ampersand Streaming (Swift)** | React 19 `renderToPipeableStream` (Node 26) | Blocking MERN `renderToString` |
| --- | --- | ---: | ---: | ---: |
| Chrome cold load | TTFB / FCP | **`1.2 ms`** / **`28 ms`** | `1.4 ms` / `36 ms` | `483.1 ms` / `512 ms` |
| 200 concurrent streams | TTFB p50 / p99 | **`16.3 ms`** / **`18.3 ms`** (`200/200`) | `46.5 ms` / `74.5 ms` (`167/200`) | `560.2 ms` / `580.0 ms` (`200/200`) |
| 500 concurrent streams | TTFB p50 / Wall | **`24.1 ms`** / **`1,053.7 ms`** (`500/500`) | `95.7 ms` / `1,095.0 ms` (`500/500`) | — |
| Peak Server RAM (RSS) | After 500 streams | **`20.9 MB`** | `157.6 MB` *(7.5×)* | `157.6 MB` *(7.5×)* |

### Suite 04 · 100,000-Row Virtualized List (60-Step Full Sweep)

| Metric | **Ampersand (`mountVirtualList`)** | React 19 + `@tanstack/react-virtual` | Difference |
| --- | ---: | ---: | --- |
| Browser JS (gzip) | **`4.6 KB`** | `83.1 KB` | **18.1× smaller** |
| Peak live DOM rows | `29` | `29` | Identical $O(\text{viewport})$ |
| Scroll step p50 / p95 / total sweep | `0.8 ms` / `1.6 ms` / `53.1 ms` | `0.8 ms` / `1.6 ms` / `52.0 ms` | Currently tied *(see Caveat #1)* |
| Browser JS Heap (100k items) | **`14.46 MB`** | `20.28 MB` | **29% less heap** |

### Suite 05 · Real Chrome Offline-First Merge & Slow-Consumer Backpressure

- **Offline Multi-Tab HLC Merge:** `10` mutations queued in Chrome `offline: true` (`33.3 ms`) + `5` concurrent live Peer B edits → `10/10` flushed on reconnect → **`15/15` merged fields on server**, `0` errors.
- **Slow-Consumer Backpressure:** `20` throttled clients (`120 ms` pause per chunk) + `100` concurrent healthy streams → `20/20` slow + `100/100` healthy succeeded (`6.5 ms` p50 / `8.9 ms` p99 healthy TTFB, `16.1 MB` RSS).

---

## Known Caveats & Sub-Optimal Areas Found by These Benchmarks

Every real weakness surfaced by the measurements above (tracked to fix next):

1. **`mountVirtualList` removes & re-clones DOM rows on scroll (`Suite 04`):** `AmpersandKernel.swift` currently calls `el.remove()` + `templateEl.content.firstElementChild.cloneNode(true)` whenever rows scroll out/in instead of recycling off-screen DOM nodes from a free pool — keeping Ampersand tied with React (`53.1 ms` vs `52.0 ms`) instead of beating it cleanly.
2. **Cold 200-row keyed mount slower than React (`Suite 01`: `5.9 ms` vs `4.0 ms`):** `LiveList`'s `applySlots` runs `row.querySelector(sl.s)` per slot for every newly cloned row. Pre-computing child path indices once per `<template>` (`buildSlotPaths(tpl)`) eliminates `200 × N` `querySelector` calls on cold mount.
3. **100-row SSR table throughput drops to `1,204 req/s` (`Suite 02` vs `20,359 req/s` in `Suite 01`):** `NormalizedEntityGraph.appendScriptTagBytes` re-sorts dictionary keys and re-scans bytes on every request even when `NormalizedEntityGraph` is unchanged, AND `TasksPage.renderHTML` builds 10 complex table rows with `RenderSession` allocations per request instead of reusing a cached rendered fragment or pre-serialized entity JSON bytes.
4. **Complex DataTable / Popover UI still requires ~180 lines of client JS (`Suite 02`):** `LiveList` handles simple keyed lists well, but faceted filters, multi-column sorting, native `<dialog>` modals, and W3C Popover API (`popover="auto"`) controls don't yet have declarative Swift primitives in `Ampersand`.
5. **Inline SVG icons inside `TasksPage` needed a custom `InlineSVG` wrapper (`Suite 02`):** `EsperluetteHTML` lacks a first-class phrasing SVG icon helper for small inline UI icons inside `<button>` / `<span>`.
6. **`HTTPServer` defaults to `maxConnectionsPerClient: 64` (`Suite 03`):** Good anti-DoS default for direct public exposure, but surprises users behind a single-IP reverse proxy or local load test unless `AmpersandHTTP` exposes a clear `AmpersandServer` helper / docs guidance for `HTTPLimits.highThroughput`.
7. **Cold Swift debug rebuild time for `--live` Hot Reload:** `esperluette dev --live` triggers a full incremental `swift build` (~2–4 s) even for CSS-only tweaks unless the theme stylesheet is hot-reloaded separately (true instant CSS HMR without process restart).
8. **Static HTML `<link>` + JS module waterfall on first paint (`Suite 03`):** Because `AmpersandDocument` emits an external `<link rel="stylesheet">` (for strict CSP without `unsafe-inline`), the browser makes a round-trip for CSS before painting (`FCP = 28 ms`), whereas inline critical CSS with an exact `'sha256-...'` CSP hash would paint in `< 10 ms` with zero extra round-trip.
