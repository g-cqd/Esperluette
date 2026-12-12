---
title: "Comparisons & Benchmarks"
summary: "Real measurements comparing Esperluette & Ampersand against React + Vite, MERN (Node/Express/React), Bun, and Qwik."
order: 10
category: "Comparisons"
---
If you already know React, Vite, Qwik, or a MERN stack (MongoDB, Express, React, Node.js), the most useful question is: **what changes in day-to-day code, how fast is it in real numbers, and when is another stack a better choice?**

This page compares the same **Task Board** app (3 initial tasks, Open/Done/Total counters, Add Task form, Toggle status button, and a 200-row keyed list stress test) built across stacks and measured on the same machine.

## Architecture at a Glance

| Stack | Languages & Config | Browser JS Model | Hot Reload | Default Security | Deployment Unit |
| --- | --- | --- | --- | --- | --- |
| **Esperluette** | Swift + `Package.swift` | **0 B JS** (pre-rendered HTML + CSS) | `esperluette dev` (zero-recompile content loop) | `script-src 'none'`, auto SRI | Static folder (`dist/`) |
| **Ampersand** | Swift + `Package.swift` | Compiled bindings + 4.0 KB kernel (no Virtual DOM) | `esperluette dev --live` + SSE CSS HMR | Strict CSP, Trusted Types, compile-time `Authorized<Cap>` & `ClientProjection` | 1 native binary (`9.5 MB` stripped) |
| **React + Vite** | JS/TS + JSX + CSS + `package.json` + `vite.config` | Client Virtual DOM (`react` + `react-dom`) | Vite Fast Refresh | Manual | Static SPA + separate API server |
| **MERN (Node + Express + React)** | JS/TS + JSX + Express + Mongoose + bundler | Server `renderToString` + client hydration + JSON API | Vite + nodemon/tsx | Manual | Node runtime + `node_modules` + SPA build |
| **Qwik + Vite** | TS + JSX + Qwik Optimizer + `vite.config` | Resumable lazy-loaded JS chunks (`$`) | Vite HMR | Manual | Node/Edge runtime + chunk manifest |

---

## Real Benchmarks (Same Task Board App)

**Test environment:** Apple M3 (16 GB RAM), macOS 27.2.1, Swift 6.4.2 (`-c release`), Bun 1.4.4, Node.js v26.13.1, Headless Google Chrome Canary. All timings are the **median of 3 runs** after warmup, using in-memory task state so the numbers measure framework overhead rather than database network latency.

### 1. JavaScript Sent to the Browser

| Stack | Raw JS | Gzipped JS | vs. Ampersand |
| --- | ---: | ---: | ---: |
| **Esperluette (static page)** | `0 B` | **`0 B`** | — |
| **Ampersand (`06-ampersand-live-board`)** | `13.6 KB` | **`5.0 KB`** *(4.0 KB kernel + 1.0 KB app)* | `1.0×` |
| **Qwik 1.12 + Vite 6** | `57.0 KB` total | **`1.6 KB`** initial loader / **`24.2 KB`** total interactive | `4.9×` total |
| **React 19 + Vite 6** | `225.8 KB` | **`69.4 KB`** | `14.0×` |

> **Why Qwik shows two numbers:** Qwik's `qwikloader` starts at `1.6 KB` gzipped because it defers downloading `core.min.js` (`19.3 KB` gzipped) until the user interacts. Ampersand ships `5.0 KB` gzipped *total* — kernel and page bindings combined — with no second runtime download on first click.

### 2. Server Rendering (`GET /`, Concurrency 16)

| Server Stack | Throughput | p50 | p95 | p99 | Server RAM (RSS) |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Ampersand** (`AmpersandDocument.response`, `collectIR: false`) | **`20,359 req/s`** | `0.75 ms` | **`1.34 ms`** | **`1.64 ms`** | **`13.7 MB`** |
| **Express 5 + React 19 SSR on Bun 1.4** | `18,725 req/s` | **`0.68 ms`** | `1.76 ms` | `2.97 ms` | `94.1 MB` *(6.9×)* |
| **Ampersand Streaming** (`AmpersandStream` + concurrent `AsyncSlot`) | `17,187 req/s` | `0.88 ms` | `1.54 ms` | `2.11 ms` | **`13.7 MB`** |
| **MERN SSR** (Node 26 + Express 5 + React 19 `renderToString`) | `11,484 req/s` | `1.09 ms` | `2.37 ms` | `4.34 ms` | `86.8 MB` *(6.3×)* |

Ampersand's fast path beats **both** Node.js MERN SSR (**1.77× faster**, **2.65× tighter p99**) and Bun 1.4 + Express 5 + React 19 (**+8.7% throughput**, **1.81× tighter p99**) while consuming **6.3×–6.9× less RAM** (`13.7 MB` vs. `86.8–94.1 MB`) and enforcing full CSP/Trusted Types headers.

### 3. Browser Runtime & 200-Row Keyed List Stress Test (Headless Chrome)

To eliminate 60 Hz (`16.67 ms`) frame-quantization bias, both apps execute synchronously (Ampersand `rt.set(...)` vs. React 19 `flushSync(...)`) followed immediately by a forced Chrome layout (`host.offsetHeight`):

| Metric | Ampersand (`es-kernel.js`) | React 19 + Vite 6 | Difference |
| --- | ---: | ---: | ---: |
| Decoded JS parsed by browser | **`13.6 KB`** | `225.8 KB` | **16.6× less JS** |
| Browser JS heap (200 live rows) | **`0.96 MB`** | `2.35 MB` | **2.4× less heap** |
| Cold mount 200 keyed rows + layout | `5.9 ms` | **`4.0 ms`** | React `1.5×` faster on cold mount |
| Reverse + flip status on 200 rows + layout | **`5.3 ms`** | `5.9 ms` | Ampersand faster on keyed updates |

> **Why cold mount vs. updates differ:** React calls `document.createElement` directly on cold mount (`4.0 ms`), whereas `LiveList` clones a `<template>` and caches each row's slot DOM nodes (`__esSlots`) on first creation (`5.9 ms`). Once mounted, cached slot updates and Keyed LIS `moveBefore()` reordering run faster than Virtual DOM diffing (`5.3 ms` vs. `5.9 ms`) at **2.4× lower JS heap**.

### 4. Dependencies & Disk Footprint

| Stack | Production Runtime | Dependencies on Disk |
| --- | --- | --- |
| **Ampersand** | 1 native binary (**`9.5 MB`** stripped; `0` runtime files) | Zero `node_modules` |
| **React 19 + Vite 6** | Browser + Node/Bun build host | `35.7 MB` across `2,266` files in `node_modules` |
| **Qwik 1.12 + Vite 6** | Browser + Node/Bun build host | `38.8 MB` across `510` files in `node_modules` |
| **MERN SSR** (`express` + `react` + `react-dom` only) | Node.js runtime + `node_modules` | `10.2 MB` across `648` files *(before Mongoose, TypeScript, or Vite)* |

### 5. Real Third-Party App Reimplementation (`shadcn/ui` v4 Tasks, 100 Tasks)

To test a realistic interactive app rather than a toy counter, we reimplemented the upstream `shadcn/ui` v4 **Tasks** data table (search, multi-select Status & Priority faceted popovers with live counts, column visibility, sorting, row selection, pagination, row action menus, and Add Task modal) from the exact upstream 100-row `tasks.json` and measured it against React 19 + `@tanstack/react-table` v8 + `lucide-react` + `zod` + Vite 6:

| Metric | Original `shadcn/ui` (React + TanStack + Lucide + Zod) | **Ampersand Reimplementation (Pure Swift)** | Difference |
| --- | ---: | ---: | --- |
| Browser JS (raw / gzip) | `368.8 KB` / `105.0 KB` | `25.9 KB` / **`7.9 KB`** | **13.3× smaller JS** |
| Browser CSS (gzip) | `1.7 KB` | **`1.2 KB`** | **1.4× smaller CSS** |
| Cold First Contentful Paint (FCP) | `172 ms` (blank `<div id="root">`) | **`72 ms`** (10 SSR rows in HTML) | **2.4× faster FCP** |
| Browser JS heap | `9.10 MB` | **`0.88 MB`** | **10.3× less heap** |
| Search `"pixel"` / Status filter / 50-row sort | `1.7 ms` / `1.3 ms` / `8.4 ms` | **`0.9 ms`** / **`0.8 ms`** / **`5.6 ms`** | **1.5×–1.9× faster** |
| Dependencies on disk | `76.2 MB` (`6,585` files in `node_modules`) | **`9.56 MB`** stripped single binary | **8× smaller** |

### 6. Async-Heavy Workload: 5 Staggered Backend Queries Under 200 & 500 Concurrent Streams

To stress concurrent I/O and streaming SSR, both stacks serve an Operations Pulse dashboard backed by **5 staggered async queries** (`25 ms`, `90 ms`, `180 ms`, `320 ms`, `480 ms`) using `AmpersandStream` (`TaskGroup` + `HTTPServer(limits: .highThroughput)`) vs. **Node 26 + Express 5 + React 19 `renderToPipeableStream` (`<Suspense>`)** and **Blocking MERN (`Promise.all` + `renderToString`)**:

| Workload | Metric | **Ampersand Streaming (Swift)** | React 19 `renderToPipeableStream` (Node 26) | Blocking MERN `renderToString` (Node 26) |
| --- | --- | ---: | ---: | ---: |
| **Chrome cold load** | TTFB / FCP | **`1.2 ms`** / **`28 ms`** | `1.4 ms` / `36 ms` | `483.1 ms` / `512 ms` *(18× slower FCP)* |
| **Chrome progressive paint** | Slot 1 (`25ms`) → Slot 5 (`480ms`) | `29.4 ms` → `493.2 ms` (`0` errors) | `27.4 ms` → `482.9 ms` | All blocked until `487.2 ms` |
| **200 concurrent streams** *(1,000 async tasks)* | TTFB p50 / p99 | **`16.3 ms`** / **`18.3 ms`** (`200/200`) | `46.5 ms` / `74.5 ms` (`167/200`) | `560.2 ms` / `580.0 ms` (`200/200`) |
| **500 concurrent streams** *(2,500 async tasks)* | TTFB p50 / Wall time | **`24.1 ms`** / **`1,053.7 ms`** (`500/500`) | `95.7 ms` / `1,095.0 ms` (`500/500`) | — |
| **Peak server RAM (after 500 streams)** | Process RSS | **`20.9 MB`** | `157.6 MB` *(7.5×)* | `157.6 MB` *(7.5×)* |

> **Operational note (`AemiHTTP` default flood guard):** `HTTPServer` defaults to `HTTPLimits.default` (`maxConnectionsPerClient: 64` per IP) to protect against single-IP socket floods. For trusted reverse proxies or high-concurrency local benchmarks from one IP, pass `limits: .highThroughput` to `HTTPServer(...)`.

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

Almost the exact same line count as JSX — except every HTML tag, CSS token, `TaskProjection` key path, and compiled client binding is checked by the Swift compiler before your server ever starts.

---

## Honest Trade-Offs: When to Pick Each Stack

- **Choose `Esperluette` (static, `0 B` JS)** when your site is content-driven (documentation, blog, portfolio, marketing, bilingual studio) and you want maximum speed, zero JS attack surface, and compile-time guarantees.
- **Choose `Ampersand`** when you want a fast, low-memory live web app (dashboards, internal tools, live feeds, offline field apps) in pure Swift with `9.5 MB` single-binary deploys and no Node.js/npm stack.
- **Choose `React + Vite` or `Next.js`** when you rely heavily on the npm UI ecosystem (Radix, Shadcn, TanStack Table, rich third-party editors/maps), need sub-second JSX Fast Refresh on massive front-end codebases, or share code with React Native.
- **Choose `Qwik`** when you want TypeScript/JSX while minimizing initial JS execution on content-heavy e-commerce apps.
- **Choose `MERN`** when your team is standardized on JavaScript end-to-end with MongoDB and values rapid prototyping with existing Express middleware over compile-time guarantees or minimal memory usage.
