# Esperluette & Ampersand Benchmarks

Reproducible, head-to-head benchmark suites comparing **Esperluette** (`0 B` JS static) and **Ampersand** (opt-in live UI, streaming SSR, virtual lists, offline HLC sync) against **SolidJS 1.9**, **Svelte 5**, **Preact 10**, **React 19**, **Qwik 1.12**, **Go `net/http`**, **Hono on Bun 1.4**, **Fastify 5 on Node 26**, **Express 5 MERN**, **TanStack Table v8**, and **TanStack Virtual v3**.

Every suite uses `bun` and Headless Chrome (Canary or stable) to verify **functional and visual parity** alongside wire sizes, server throughput, memory (RSS), browser heap, and synchronous forced-layout timings.

## Suites

| Suite | Workload | Baselines | Run Command |
| --- | --- | --- | --- |
| **`01-task-board-ssr`** | Task Board SSR + 200-row keyed list mount & reverse | React 19 + Vite 6, Qwik 1.12, Node 26 MERN SSR, Bun 1.4 Express + React SSR | `bun Benchmarks/01-task-board-ssr/run.mjs` |
| **`02-shadcn-tasks`** | Real third-party **`shadcn/ui` v4 Tasks** app (100 upstream tasks, faceted search/filters, sorting, pagination, column toggles, modals) | React 19 + `@tanstack/react-table` v8 + `lucide-react` + `zod` + Vite 6 | `bun Benchmarks/02-shadcn-tasks/run.mjs` |
| **`03-async-streaming`** | 5 staggered async backend queries (`25 / 90 / 180 / 320 / 480 ms`) under **200 & 500 concurrent streams** + Chrome progressive slot paint | Node 26 + Express 5 + React 19 `renderToPipeableStream` (`<Suspense>`) & Blocking MERN | `bun Benchmarks/03-async-streaming/run.mjs` |
| **`04-virtual-list-100k`** | **100,000-row** virtualized list (`3,600,000 px`), 60-step full sweep with forced layout | React 19 + `@tanstack/react-virtual` v3 + Vite 6 | `bun Benchmarks/04-virtual-list-100k/run.mjs` |
| **`05-offline-sync-soak`** | Real Chrome `offline: true` IndexedDB queue + concurrent Peer B writes + HLC merge, plus **20 stalled 3G consumers** alongside 100 healthy streams | `Ampersand` `OptimisticRebaseEngine` + `AemiHTTP` `HTTPServer` | `bun Benchmarks/05-offline-sync-soak/run.mjs` |
| **`06-speed-demons`** | **Speed-Demon Showdown:** fastest client UI compilers + fastest HTTP/streaming servers | **SolidJS 1.9, Svelte 5, Preact 10, Go `net/http` (goroutines + Flusher), Hono on Bun 1.4, Fastify 5 on Node 26** | `bun Benchmarks/06-speed-demons/run.mjs` |
| **`07-diverse-workloads`** | **5 Real-World Scenarios:** un-cached personalized per-user SSR (`AmpersandShell`), disk-backed SQLite WAL (80/20 R/W), 100-client WebSocket fan-out, 20 MB streaming upload + SHA-256, and zero-custom-JS `LiveTable` E2E | **Go 1.26 `html/template` & `io.Copy`, Bun 1.4 (`bun:sqlite` + WS Pub/Sub), Node 26 (`node:sqlite`)** | `bun Benchmarks/07-diverse-workloads/run.mjs` |

Run all suites together (or pass suite numbers):

```sh
bun Benchmarks/run-all.mjs            # Run all 7 suites
bun Benchmarks/run-all.mjs 06 07      # Run Speed Demons & Diverse Workloads
```

---

## Reference Results (Apple M3 · 16 GB RAM · macOS 27.2.1 · Swift 6.4.2 Release · Go 1.26 · Bun 1.4.4 · Node 26.13)

### Suite 06 · Speed-Demon Server Showdown (`GET /` SSR & 200 Concurrent Async Streams)

| Server Stack | `GET /` Throughput (c=16) | `GET /` p50 / p99 | Server RAM (RSS) | 200 Streams TTFB p50 / p99 | 200 Streams Wall (5 slots, max 480ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Ampersand (`AemiHTTP` + `AmpersandPageCache`)** | **`89,481 req/s`** | `0.17 ms` / **`0.44 ms`** | **`11.7 MB`** | **`7.6 ms`** / `9.5 ms` (`200/200`) | `541.5 ms` |
| **Go 1.26 `net/http` + `html/template` + `Flusher`** | `98,297 req/s` | `0.15 ms` / `0.47 ms` | `20.2 MB` *(1.7×)* | `11.0 ms` / `13.8 ms` (`200/200`) | `493.5 ms` |
| **Hono 4 on Bun 1.4** | **`130,411 req/s`** | **`0.11 ms`** / `0.47 ms` | `45.5 MB` *(3.9×)* | `7.8 ms` / **`9.1 ms`** (`200/200`) | **`490.1 ms`** |
| **Fastify 5 on Node 26** | `84,991 req/s` | `0.16 ms` / `0.41 ms` | `87.7 MB` *(7.5×)* | `7.7 ms` / `9.6 ms` (`200/200`) | `503.2 ms` |
| **Node 26 + Express 5 + React 19 SSR** *(Suite 01/03)* | `11,484 req/s` | `1.09 ms` / `4.34 ms` | `86.8–159.5 MB` | `60.7 ms` / `88.9 ms` (`196/200`) | `572.6 ms` |

### Suite 06 · Speed-Demon Client Showdown (200-Row Keyed Mount & Reverse + Layout, 5-Run Median)

| Client Framework | Gzipped JS | Browser JS Heap | Mount 200 Rows | Reverse + Toggle 200 Rows |
| --- | ---: | ---: | ---: | ---: |
| **SolidJS 1.9 + Vite 6** *(bare divs)* | **`4.0 KB`** | `1.69 MB` | **`2.0 ms`** | `2.6 ms` |
| **Preact 10 + Vite 6** *(bare divs)* | `6.0 KB` | `2.58 MB` | `2.3 ms` | **`2.5 ms`** |
| **Ampersand (`bindListFast`, compiled inline updater)** *(full styled Task Board)* | `7.2 KB` | **`1.46 MB`** | `3.0 ms` | `3.2 ms` |
| **Svelte 5 + Vite 6** *(bare divs)* | `15.5 KB` | `4.69 MB` | `3.3 ms` | `4.7 ms` |
| **React 19 + Vite 6** *(Suite 01)* | `69.4 KB` | `2.35 MB` | `4.0 ms` | `5.9 ms` |

### Suite 07 · Diverse Real-World Workloads (Personalized SSR, SQLite WAL, 100-WS Fan-Out, 20 MB Upload, `LiveTable`)

| Scenario | Metric | **Ampersand (Swift 6.4)** | Go 1.26 | Bun 1.4 | Node 26 |
| --- | --- | ---: | ---: | ---: | ---: |
| **A. Un-Cached Personalized Per-User SSR** *(2,000 unique users, 0 shared cache)* | Throughput / p99 / RSS | **`72,163 req/s`** / **`0.40 ms`** / **`13.0 MB`** | `69,396 req/s` / `0.72 ms` / `19.8 MB` | **`109,118 req/s`** / `0.39 ms` / `37.5 MB` | `63,749 req/s` / `0.85 ms` / `72.9 MB` |
| **B. Real Disk-Backed SQLite WAL** *(10k rows, 80% read / 20% write)* | Throughput / p99 / RSS | `30,795 req/s` / **`1.05 ms`** / **`13.3 MB`** | — | **`37,557 req/s`** / `2.45 ms` / `43.8 MB` | `17,686 req/s` / `2.70 ms` / `78.2 MB` |
| **C. 100-Client WebSocket Fan-Out** *(10,000 delivered frames)* | Wall / p99 / RSS | `41.1 ms` / `2 ms` / `72.9 MB` *(10k/10k)* | — | **`19.6 ms`** / **`1 ms`** / **`44.3 MB`** | — |
| **D. 20 MB Streaming Upload + SHA-256** | Throughput / RSS Delta | `1,681 MB/s` / **`+0.0 MB`** *(match)* | **`2,174 MB/s`** / **`+0.0 MB`** | `1,587–1,852 MB/s` / `+9.7–13.5 MB` | `1,439–1,471 MB/s` / `+14.4 MB` |
| **E. Zero-Custom-JS `LiveTable`** *(100 tasks, Chrome E2E)* | Search / Facet / Select / Paging | **`0` errors**, `14` search, `25` facet, `10/25` selected, `Page 2 of 3` | — | — | — |

*(Honest note: SolidJS, Svelte 5, and Preact ran bare unstyled `<div>` rows while Ampersand ran the full styled CSS-grid Task Board with header/metrics/form; even so, SolidJS and Preact still lead on raw cold-mount speed, while Ampersand achieves the lowest JS heap of all 5 frameworks.)*

### Suite 02 · Third-Party `shadcn/ui` v4 Tasks (100 Upstream Tasks)

| Metric | Original `shadcn/ui` (React + TanStack + Lucide + Zod) | **Ampersand Reimplementation** | Difference |
| --- | ---: | ---: | --- |
| Browser JS (gzip) | `105.0 KB` | **`8.8 KB`** | **12.0× smaller** |
| Browser CSS (gzip) | `1.7 KB` | **`1.5 KB`** | **1.14× smaller** |
| Cold FCP / DCL | `144 ms` / `40 ms` | **`68 ms`** / **`23.1 ms`** | **2.1× faster FCP** |
| Browser JS Heap | `7.64 MB` | **`1.77 MB`** | **4.3× less heap** |
| Search / Facet filter / 50-row sort | `1.5 ms` / `1.2 ms` / `7.6 ms` | **`1.0 ms`** / **`0.9 ms`** / **`5.2 ms`** | **1.3×–1.5× faster** |
| Server SSR `GET /` (100 tasks + 10 SSR rows, c=16) | Client-only SPA | **`20,039 req/s`** (`0.55 ms` p50, `13.2 MB` RSS) | **21.9× jump** via `AmpersandPageCache` |
| Computed style parity (`tableLayout`, `thWidths`, borders) | Baseline | **`EXACT MATCH: true`** | Pixel-identical |
| Dependencies on disk | `76.2 MB` (`6,585` files) | **`9.56 MB`** stripped single binary | **8× smaller** |

### Suite 04 · 100,000-Row Virtualized List (60-Step Full Sweep + Forced Layout)

| Metric | **Ampersand (`mountVirtualList`, recycled DOM pool)** | React 19 + `@tanstack/react-virtual` | Difference |
| --- | ---: | ---: | --- |
| Browser JS (gzip) | **`4.9 KB`** | `83.1 KB` | **17.0× smaller** |
| Peak live DOM rows | `29` | `29` | Identical $O(\text{viewport})$ |
| Scroll step p50 / p95 / total 60-step sweep | **`0.5 ms`** / **`0.8 ms`** / **`29.6 ms`** | `0.7 ms` / `1.1 ms` / `44.5 ms` | **1.5× faster** *(1.8× faster than pre-fix `53.1 ms`)* |
| Browser JS Heap (100k items) | **`14.5 MB`** | `20.3 MB` | **29% less heap** |

### Suite 05 · Real Chrome Offline-First Merge & Slow-Consumer Backpressure

- **Offline Multi-Tab HLC Merge:** `10` edits queued in Chrome `offline: true` (`33.3 ms`) + `5` concurrent live Peer B writes → `10/10` flushed on reconnect → **`15/15`** merged fields on server (`0` errors).
- **Slow-Consumer Backpressure:** `20` stalled clients (`120 ms` pause per chunk) + `100` concurrent healthy streams → `20/20` slow + `100/100` healthy (`6.5 ms` p50 / `8.9 ms` p99 healthy TTFB, `16.1 MB` RSS).

---

## Caveats Fixed in This Cycle & Remaining Gaps

### Fixed & Verified

| # | Caveat Found | Fix Shipped | Measured Result |
| --- | --- | --- | --- |
| **1** | `mountVirtualList` removed & re-cloned rows on scroll | Free-list DOM node recycling pool in `AmpersandKernel` | 100k-row sweep: `53.1 ms` → **`29.6 ms`** (**1.8× faster**, beats `@tanstack/react-virtual`'s `44.5 ms`) |
| **2** | Cold 200-row `LiveList` ran `querySelector` per slot per row | Pre-compiled child-index paths (`compileSlotPaths`) once per `<template>` | 200-row mount: `5.9 ms` → **`2.7–3.8 ms`**; reverse: `5.3 ms` → **`2.7–3.9 ms`** |
| **3** | Repeated `GET /` re-rendered AST & re-scanned JSON every request | `FrozenEntityGraph` + `AmpersandPageCache` + `Rendered.fullHTMLBytes` | Live Board: `20k` → **`89,481 req/s`** (**4.5×**, beats Fastify 5); `shadcn/ui` Tasks: `914` → **`20,039 req/s`** (**21.9×**) |
| **4** | Modals, popovers & virtual lists required custom JS boilerplate | Declarative `LiveDialog`, `LiveDialogTrigger`, `LivePopover` (`popover="auto"`), and `LiveVirtualList<Item>` | Native `<dialog>` + W3C Popover API + 100k virtual lists in typed Swift |
| **5** | Inline SVG icons inside buttons needed custom wrapper structs | First-class `EsperluetteHTML.inlineSVG(paths:)` (`HTMLInteractiveSafe`) | Deleted custom `InlineSVG` struct from `TasksPage.swift` |
| **6** | External `<link>` CSS added an extra round-trip on tiny apps | `AmpersandDocument.render(..., inlineCSS: true)` + `AmpersandThemeBundle.cspStyleHash` | Zero `unsafe-inline`, zero CSS network round-trip |
| **7** | `HTTPServer` default 64-conn/IP limit surprised proxy/load benchmarks | `AmpersandServer.run(profile: .publicDefault | .behindProxy | .hardened)` | Clean 1-line server boot with explicit concurrency profile |
| **8** | `esperluette dev --live` rebuilt Swift even on CSS/asset edits | `POST /__amp_hmr/css` + separate `assets/`/`styles/` watcher in `DevCommand` | Instant CSS HMR push without Swift recompilation |

### Remaining Honest Gaps (Tracked Next)

- **Per-connection WebSocket memory in `AemiHTTP` (`Suite 07C`):** 100 simultaneous WebSocket connections grew RSS from `13.3 MB` → `72.9 MB` (`~600 KB` per open WS connection vs. Bun's `~0.5 MB` total delta), making `AemiHTTP`'s WebSocket per-connection buffer sizing the top next optimization target for high-connection-count chat/collab servers.
- **Raw cold-mount vs. SolidJS / Preact (`Suite 06`):** Monomorphic `bindListFast` pushed Ampersand ahead of Svelte 5 (`3.0 / 3.2 ms` vs `3.3 / 4.7 ms`), while SolidJS (`2.0 / 2.6 ms`) and Preact (`2.3 / 2.5 ms`) still lead by `~0.7–1.0 ms` on bare unstyled rows.
- **Kernel tree-shaking (`Suite 06`):** Including `LiveTable` in the shared `es-kernel.js` raised the combined Task Board bundle from `5.8 KB` → `7.2 KB` gzipped; splitting `es-table.js` into an on-demand module when a page uses `LiveTable` would restore the core kernel to `~3.8 KB` gzipped.
