---
title: "Comparisons & Benchmarks"
summary: "Real measurements comparing Esperluette & Ampersand against SolidJS 1.9, Svelte 5, Preact 10, React 19, Qwik, Go net/http, Hono/Bun, Fastify/Node & MERN."
order: 10
category: "Comparisons"
---
If you already know React, SolidJS, Svelte, Preact, Qwik, Go, Hono/Bun, Fastify, or MERN, the most useful question is: **how does Esperluette + Ampersand hold up against the fastest modern tools — not just React — and where are the honest trade-offs?**

All 6 reproducible suites live in [`Benchmarks/`](https://github.com/g-cqd/Esperluette/tree/main/Benchmarks) and run on **Apple M3 (16 GB RAM, macOS 27.2.1), Swift 6.4.2 (`-c release`), Go 1.26, Bun 1.4.4, Node.js 26.13, and Headless Chrome Canary**.

## 1. Speed-Demon Server Showdown (`GET /` SSR & 200 Concurrent Async Streams)

Same Task Board SSR page (`1,000 req`, concurrency `16`, median of 3 runs) plus **200 concurrent 5-slot async streams** (`25 / 90 / 180 / 320 / 480 ms` staggered backend queries):

| Server Stack | `GET /` Throughput | `GET /` p50 / p99 | Server RAM (RSS) | 200 Streams TTFB p50 / p99 | 200 Streams Wall |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Ampersand (`AemiHTTP` + `AmpersandPageCache`)** | **`89,481 req/s`** | `0.17 ms` / **`0.44 ms`** | **`11.7 MB`** | **`7.6 ms`** / `9.5 ms` (`200/200`) | `541.5 ms` |
| **Go 1.26 `net/http` + `html/template` + `Flusher`** | `98,297 req/s` | `0.15 ms` / `0.47 ms` | `20.2 MB` *(1.7×)* | `11.0 ms` / `13.8 ms` (`200/200`) | `493.5 ms` |
| **Hono 4 on Bun 1.4** | **`130,411 req/s`** | **`0.11 ms`** / `0.47 ms` | `45.5 MB` *(3.9×)* | `7.8 ms` / **`9.1 ms`** (`200/200`) | **`490.1 ms`** |
| **Fastify 5 on Node 26** | `84,991 req/s` | `0.16 ms` / `0.41 ms` | `87.7 MB` *(7.5×)* | `7.7 ms` / `9.6 ms` (`200/200`) | `503.2 ms` |
| **Express 5 + React 19 SSR (Node 26)** | `11,484 req/s` | `1.09 ms` / `4.34 ms` | `86.8–159.5 MB` | `60.7 ms` / `88.9 ms` (`196/200`) | `572.6 ms` |
| **Blocking MERN `renderToString` (Node 26)** | — | — | `159.5 MB` | `539.3 ms` / `558.9 ms` | `559.8 ms` |

- With `AmpersandPageCache` (versioned per-mutation byte cache), Ampersand reaches **89,481 req/s** — beating Fastify 5 on Node 26, reaching **91% of compiled Go `net/http`** with tighter p99 (`0.44 ms` vs `0.47 ms`), using **the lowest RAM of every server tested (`11.7 MB`)**, and achieving the **fastest TTFB p50 (`7.6 ms`)** under 200 concurrent async streams.
- *Un-cached note:* Personalized pages that must re-render dynamic Swift views per user without sharing a cache entry run at **`~20,359 req/s`** (small boards) to **`~1,200–3,400 req/s`** (dense multi-table dashboards with 80 candles + 40 orderbook levels).

## 2. Speed-Demon Client Showdown (200-Row Keyed Mount & Reverse + Forced Layout)

Synchronous updates (`flushSync` / signal write) followed immediately by forced Chrome layout (`host.offsetHeight`), 5-run median:

| Client Framework | Gzipped JS | Browser JS Heap | Mount 200 Rows | Reverse + Toggle 200 Rows |
| --- | ---: | ---: | ---: | ---: |
| **Esperluette (static page)** | **`0 B`** | `0 MB` | — | — |
| **Ampersand counter-only page** *(tree-shaken `bundleKernel: true`)* | **`1.5 KB`** | — | — | — |
| **SolidJS 1.9 + Vite 6** | `4.0 KB` | `1.70 MB` | **`1.9 ms`** | **`2.4 ms`** |
| **Ampersand Task Board** *(tree-shaken single file, `bindListFast`)* | `4.1 KB` | **`1.44 MB`** | `2.5 ms` | `2.5 ms` |
| **Preact 10 + Vite 6** | `6.0 KB` | `3.17 MB` | `2.1 ms` | `2.5 ms` |
| **Svelte 5 + Vite 6** | `15.5 KB` | `4.62 MB` | `2.4 ms` | `3.7 ms` |
| **Qwik 1.12 + Vite 6** | `1.6 KB` init / `24.2 KB` total | — | — | — |
| **React 19 + Vite 6** | `69.4 KB` | `2.35 MB` | `4.0 ms` | `5.9 ms` |

> **Per-page tree-shaking (`bundleKernel: true`):** Ampersand inspects each page's `LiveIR` (`ir.requiredKernelFeatures`) and emits **one self-contained ES module** containing only the exact slices that page uses (`1.5 KB` gz for counters, `3.0 KB` gz for lists, `4.1 KB` gz for the full Task Board — matching SolidJS's `4.0 KB` with zero separate kernel round-trip and the **lowest browser JS heap (`1.44 MB`)** of all 5 frameworks).

## 3. Real Third-Party App Reimplementation (`shadcn/ui` v4 Tasks, 100 Upstream Tasks)

Pixel-identical reimplementation (`EXACT MATCH: true` across computed table layout, column widths, borders, and shadows) of upstream `shadcn/ui` v4 Tasks (search, multi-select Status & Priority faceted popovers with live counts, sorting, column visibility, row selection, pagination, row action menus, and Add Task modal):

| Metric | Original `shadcn/ui` (React 19 + TanStack Table + Lucide + Zod) | **Ampersand Reimplementation (Pure Swift)** | Difference |
| --- | ---: | ---: | ---: |
| Browser JS (gzip) | `105.0 KB` | **`8.8 KB`** | **12.0× smaller JS** |
| Browser CSS (gzip) | `1.7 KB` | **`1.5 KB`** | **1.14× smaller CSS** |
| Cold First Contentful Paint (FCP) | `144 ms` (blank `<div id="root">`) | **`68 ms`** (10 SSR rows in HTML) | **2.1× faster FCP** |
| Browser JS Heap | `7.64 MB` | **`1.77 MB`** | **4.3× less heap** |
| Search / Facet filter / 50-row sort | `1.5 ms` / `1.2 ms` / `7.6 ms` | **`1.0 ms`** / **`0.9 ms`** / **`5.2 ms`** | **1.3×–1.5× faster** |
| Server SSR `GET /` (100 tasks + 10 SSR rows) | Client-only SPA | **`20,039 req/s`** (`0.55 ms` p50, `13.2 MB` RAM) | Full SSR + RBAC API |
| Dependencies on disk | `76.2 MB` (`6,585` files in `node_modules`) | **`9.56 MB`** stripped single binary | **8× smaller** |

## 4. Diverse Real-World Scenarios (`Benchmarks/07-diverse-workloads`)

Beyond static boards and synthetic loops, Suite 07 tests five completely different workloads:

| Scenario | Metric | **Ampersand (Swift 6.4)** | Go 1.26 | Bun 1.4 | Node 26 |
| --- | --- | ---: | ---: | ---: | ---: |
| **Un-Cached Personalized SSR** *(2,000 unique users, `AmpersandShell`)* | Throughput / p99 / RSS | **`72,163 req/s`** / **`0.40 ms`** / **`13.0 MB`** | `69,396 req/s` / `0.72 ms` / `19.8 MB` | **`109,118 req/s`** / `0.39 ms` / `37.5 MB` | `63,749 req/s` / `0.85 ms` / `72.9 MB` |
| **Disk-Backed SQLite WAL** *(10k rows, 80% read / 20% write)* | Throughput / p99 / RSS | `30,795 req/s` / **`1.05 ms`** / **`13.3 MB`** | — | **`37,557 req/s`** / `2.45 ms` / `43.8 MB` | `17,686 req/s` / `2.70 ms` / `78.2 MB` |
| **100-Client WebSocket Fan-Out** *(10,000 delivered frames, with `AemiHTTP exp/ws-memory-fix`)* | Wall / p99 / RSS | `53.6 ms` / `2 ms` / **`21.5 MB`** | — | **`20.6 ms`** / **`1 ms`** / `43.6 MB` | — |
| **20 MB Streaming Upload + SHA-256** | Throughput / RSS Delta | `1,600–1,681 MB/s` / **`+0.0–0.8 MB`** | **`2,083–2,174 MB/s`** / **`+0.0 MB`** | `464–1,852 MB/s` / `+9.7–13.5 MB` | `1,408–1,471 MB/s` / `+14.2 MB` |
| **100k-Row Virtual List** *(60-step sweep, `Suite 04`)* | Sweep / JS gzip / Heap | **`29.6 ms`** / **`4.9 KB`** / **`14.5 MB`** | — | — | React + TanStack Virtual: `44.5 ms` / `83.1 KB` / `20.3 MB` |

- **Real Chrome Offline-First Merge (`Suite 05`):** 10 offline edits queued in IndexedDB (`33.3 ms`) + 5 concurrent live Peer B edits converge cleanly to **`15 / 15`** merged fields on reconnect with `0` errors; 20 stalled 3G consumers alongside 100 healthy streams keep healthy TTFB at `6.5 ms` p50 (`16.1 MB` RSS).
- **Zero-Custom-JS `LiveTable` (`Suite 07E`):** declarative Swift `LiveTable<Item>` delivers search, multi-select W3C Popover facets, sorting, column visibility, row selection, and pagination with `0` custom client JS and `0` CSP/Console errors.
- **WebSocket RAM Fix Verified (`Suite 07C`):** lazy/pooled `PermessageDeflate` + RFC 7692 `no_context_takeover` in `AemiHTTP` (`exp/ws-memory-fix`) cut 100-WebSocket RSS from `72.9 MB` → **`21.5 MB`** (**-86% per-socket RAM**, half of Bun's `43.6 MB`).

---

## Code Comparison: Same Live Counter & Task List

### React + Vite (Client SPA — Needs a Separate Backend API & CSS File)

```jsx
export default function App() {
  const [tasks, setTasks] = useState(initialTasks);
  const openCount = useMemo(() => tasks.filter(t => t.status === "OPEN").length, [tasks]);
  const doneCount = tasks.length - openCount;

  return (
    <main className="shell">
      <span className={`badge ${openCount > 0 ? "alert" : ""}`}>
        {openCount > 0 ? `${openCount} open` : "All clear"}
      </span>
      <strong>{openCount + doneCount}</strong>
      <div id="task-list">
        {tasks.map(t => (
          <div key={t.id} className="row">
            <span>{t.id}</span>
            <span>{t.title}</span>
            <span className={`pill ${t.status === "DONE" ? "done" : "open"}`}>{t.status}</span>
            <button onClick={() => toggle(t.id)}>Toggle</button>
          </div>
        ))}
      </div>
    </main>
  );
}
```

### Ampersand (Server HTML + Live Client Updates + Compacted CSS + KeyPath Safety in One File)

```swift
let openCount = Signal("openCount", initial: snapshot.openCount)
let doneCount = Signal("doneCount", initial: snapshot.doneCount)
let total = Derived<Int>("total", openCount + doneCount)
let hasOpen = Derived<Bool>("hasOpen", openCount > 0)
let badgeText = Derived<String>("badgeText", hasOpen.when(then: "\(openCount) open", else: "All clear"))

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
```

---

## Honest Trade-Offs: When to Pick Each Stack

- **Choose `Esperluette` (static, `0 B` JS)** for content-driven sites (documentation, blogs, portfolios, marketing, bilingual studios).
- **Choose `Ampersand`** when you want a single-binary (`~9.5 MB`), ultra-low-RAM (`11–21 MB`) Swift web app with compile-time HTML/CSS/DTO/RBAC guarantees, streaming SSR, virtual lists, and zero `node_modules`.
- **Choose `SolidJS` / `Svelte 5` / `Preact`** when you want peak client-side JS ergonomics and raw DOM creation speed inside a JS/TS front-end ecosystem.
- **Choose `React + Vite` / `Next.js`** when you depend on the massive npm UI ecosystem (Radix, Shadcn, rich editors/maps) or share code with React Native.
- **Choose `Go net/http` or `Hono on Bun`** when you want pure raw HTTP/JSON API throughput (`100k–130k req/s`) and already write Go or TypeScript.
