---
title: "Comparisons & Benchmarks"
summary: "Real measurements comparing Esperluette & Ampersand against React + Vite, MERN (Node/Express/React), and Qwik."
order: 10
category: "Comparisons"
---
If you already know React, Vite, Qwik, or a MERN stack (MongoDB, Express, React, Node.js), the most useful question is not "what buzzwords does this use?" — it is: **what changes in day-to-day code, how fast is it in real numbers, and when is another stack a better choice?**

This page compares the same small **Task Board** app (3 initial tasks, Open/Done/Total counters, Add Task form, Toggle status button, and a 200-row keyed list reorder test) built across stacks and measured on the same machine.

## Architecture at a Glance

| Stack | Languages & Config | Browser JS Model | Default Security | Deployment Unit |
| --- | --- | --- | --- | --- |
| **Esperluette** | Swift + `Package.swift` | **0 B JS** (pre-rendered HTML + CSS) | `script-src 'none'`, auto SRI | Static folder (`dist/`) |
| **Ampersand** | Swift + `Package.swift` | Compiled bindings + 3.7 KB kernel (no Virtual DOM) | Strict CSP, Trusted Types, compile-time `Authorized<Cap>` & `ClientProjection` | 1 native binary |
| **React + Vite** | JS/TS + JSX + CSS + `package.json` + `vite.config` | Client Virtual DOM (`react` + `react-dom`) | Manual | Static SPA + separate API server |
| **MERN (Node + Express + React)** | JS/TS + JSX + Express + Mongoose + Vite/bundler | Server `renderToString` + client hydration + JSON API | Manual (helmet, CORS, DTO filtering) | Node runtime + `node_modules` + SPA build |
| **Qwik + Vite** | TS + JSX + Qwik Optimizer + `vite.config` | Resumable lazy-loaded JS chunks (`$` boundaries) | Manual | Node/Edge runtime + chunk manifest |

### What Actually Gets Simpler

In a typical MERN or React + Vite project, adding one field to a database record means touching a Mongoose/DB schema, an Express route, a TypeScript interface, a `fetch()` call, a React component, and a CSS class name — across two runtimes and dozens of config files.

In Esperluette + Ampersand, your HTML tags, CSS classes, DTOs (`ClientProjection`), permission checks (`Authorized<Cap>`), and live UI bindings live in one Swift package checked by one compiler.

---

## Real Benchmarks (Same Task Board App)

**Test environment:** Apple M3 (16 GB RAM), macOS 27.2.1, Swift 6.4.2 (`-c release`), Bun 1.4.4, Node.js v26.13.1, Headless Google Chrome Canary. All HTTP and browser timings below are the **median of 3 runs** after warmup, using in-memory task state so the numbers measure framework overhead rather than database network latency.

### 1. JavaScript Sent to the Browser

| Stack | Raw JS | Gzipped JS | vs. Ampersand |
| --- | ---: | ---: | ---: |
| **Esperluette (static page)** | `0 B` | **`0 B`** | — |
| **Ampersand (`06-ampersand-reactive`)** | `12.9 KB` | **`4.7 KB`** *(3.7 KB kernel + 1.0 KB app)* | `1.0×` |
| **Qwik 1.12 + Vite 6** | `57.0 KB` total | **`1.6 KB`** initial loader / **`24.2 KB`** total interactive | `5.1×` total |
| **React 19 + Vite 6** | `225.8 KB` | **`69.4 KB`** | `14.8×` |

> **Why Qwik shows two numbers:** Qwik's `qwikloader` starts very small (`1.6 KB` gzipped) because it delays downloading `core.min.js` (`19.3 KB` gzipped) until the user interacts. Ampersand ships `4.7 KB` gzipped *total* — including the kernel and compiled page bindings — with no second runtime download on first click.

### 2. Server Rendering (`GET /`, 1,000 Requests @ Concurrency 16)

| Server Stack | Throughput | p50 | p95 | p99 | Server RAM (RSS) |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Ampersand** (Swift `AemiHTTP`, streaming SSR + `AsyncSlot`) | `12,099 req/s` | `1.23 ms` | `2.32 ms` | **`3.07 ms`** | **`15.2 MB`** |
| **MERN SSR** (Node 26 + Express 5 + React 19 `renderToString`) | `11,484 req/s` | `1.09 ms` | `2.37 ms` | `4.34 ms` | `86.8 MB` *(5.7×)* |
| **Express 5 + React 19 SSR on Bun 1.4** | **`18,725 req/s`** | **`0.68 ms`** | **`1.76 ms`** | `2.97 ms` | `94.1 MB` *(6.2×)* |

> **Reading this honestly:** On a tiny 3-row unstreamed string template, Bun + Express achieves higher raw requests/sec than Swift `AemiHTTP`'s chunked streaming response — while using **6.2× more memory** (`94.1 MB` vs. `15.2 MB`). Compared to standard Node.js MERN SSR, Ampersand delivers slightly higher throughput, tighter p99 tail latency (`3.07 ms` vs. `4.34 ms`), and **5.7× lower RAM** — while streaming an async slot and enforcing full CSP/Trusted Types headers.

### 3. Browser Runtime & 200-Row Keyed List Stress Test (Headless Chrome)

Both apps start from the 3-row board, mount 200 keyed rows, and then reverse the array while flipping every row's status (`OPEN` ↔ `DONE`):

| Metric | Ampersand (`es-kernel.js`) | React 19 + Vite 6 | Difference |
| --- | ---: | ---: | ---: |
| Decoded JS parsed by browser | **`12.9 KB`** | `225.8 KB` | **17.5× less JS** |
| Browser JS heap after load | **`0.73 MB`** | `1.65 MB` | **2.3× less heap** |
| Mount 200 keyed rows | **`2.2 ms`** | `13.4 ms` | **6.1× faster** |
| Reverse + toggle 200 keyed rows | **`12.3 ms`** | `24.7 ms` | **2.0× faster** |

### 4. Dependencies & Disk Footprint

| Stack | Production Runtime | Dependencies on Disk |
| --- | --- | --- |
| **Ampersand** | 1 native binary (`20.2 MB` stripped; `0` runtime files) | Zero `node_modules` |
| **React 19 + Vite 6** | Browser + Node/Bun build host | `35.7 MB` across `2,266` files in `node_modules` |
| **Qwik 1.12 + Vite 6** | Browser + Node/Bun build host | `38.8 MB` across `510` files in `node_modules` |
| **MERN SSR** (`express` + `react` + `react-dom` only) | Node.js runtime + `node_modules` | `10.2 MB` across `648` files *(before Mongoose, TypeScript, or Vite)* |

---

## Code Comparison: Same Counter & Live List

### React + Vite (Client SPA — Needs a Separate Backend API)

```jsx
// App.jsx (plus vite.config.js, package.json, style.css, and an Express API server)
export default function App() {
  const [tasks, setTasks] = useState(initialTasks);
  const openCount = useMemo(() => tasks.filter(t => t.status === "OPEN").length, [tasks]);

  return (
    <main className="shell">
      <strong>{openCount} open</strong>
      {tasks.map(t => (
        <div key={t.id} className="row">
          <span>{t.title}</span>
          <span className={`pill ${t.status === "DONE" ? "done" : "open"}`}>{t.status}</span>
        </div>
      ))}
    </main>
  );
}
```

### Ampersand (Server HTML + Live Client Updates + Compacted CSS in One Swift File)

```swift
let openCount = Signal<Int>("openCount", initial: snapshot.openCount)
let doneCount = Signal<Int>("doneCount", initial: snapshot.doneCount)
let totalCount = Derived<Int>("totalCount", openCount + doneCount)

// Same Swift view renders initial SSR HTML AND compiles the 1 KB client bindings:
main(classes: [BoardTheme.boardShell]) {
    ReactiveText(id: "metric-total", initial: "\(snapshot.tasks.count)", expr: totalCount.expr, tag: "strong")
    ReactiveForEach(
        hostID: "task-list",
        templateID: "tpl-task-row",
        signalID: "tasksList",
        keyField: "id",
        slots: [
            .init(selector: "[data-f='title']", field: "title"),
            .init(selector: "[data-f='status']", field: "status", classWhenEq: ("DONE", BoardTheme.boardPillDone)),
            .init(selector: "[data-f='status']", field: "status", classWhenEq: ("OPEN", BoardTheme.boardPillOpen))
        ]
    ) {
        div(classes: [BoardTheme.boardRow]) {
            span(.data("f", "title")) { "" }
            span(classes: [BoardTheme.boardPill], .data("f", "status")) { "" }
        }
    }
}
```

---

## Honest Trade-Offs: When to Pick Each Stack

No single tool wins every workload. Choose based on your actual constraints:

- **Choose `Esperluette` (static, `0 B` JS)** when your site is content-driven (documentation, blog, portfolio, marketing, bilingual studio) and you want maximum speed, zero JS attack surface, and compile-time guarantees.
- **Choose `Ampersand`** when your team already likes Swift and wants a fast, low-memory live web app (dashboards, internal tools, live feeds, offline field apps) without maintaining a separate Node.js/npm/bundler stack.
- **Choose `React + Vite` or `Next.js`** when you rely heavily on the npm UI ecosystem (Radix, Shadcn, TanStack Table, rich third-party editors/maps), need a large JavaScript hiring pool, or share code with an existing React Native team.
- **Choose `Qwik`** when you want to stay in TypeScript/JSX while minimizing initial JS execution on large content-heavy e-commerce or marketing apps.
- **Choose `MERN`** when your team is standardized on JavaScript end-to-end with MongoDB and values rapid prototyping with existing Express middleware over strict compile-time safety or minimal memory usage.
