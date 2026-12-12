# RFC: Evolving Esperluette from Pure SSG to Hybrid Static + SPA & Dynamic Content

> **Implementation Status (`exp/tierless-reactive`):** The opt-in **`Ampersand`** library product (`Sources/Ampersand/`) implements the reactive client runtime, tierless compiler, streaming SSR, object-capability security, offline HLC sync, and binary WebSocket foundations described below — while keeping `Esperluette` strictly zero-JS (`0 B` JS when only `Esperluette` is imported).
>
> | Area | Status | Implemented Modules / Types |
> | --- | --- | --- |
> | Push-pull reactive DAG + zero-`innerHTML` kernel | **Implemented** | `Signal`, `Derived`, `ReactiveExpr`, `ReactiveJSCompiler`, `ReactiveKernelRuntime` (`es-kernel.js`) |
> | Typed DOM bindings, O(1) events & Keyed-LIS lists | **Implemented** | `ReactiveText`, `ReactiveClassToggle`, `ReactiveActionTrigger`, `ReactiveForEach`, `ReactiveIRPreferenceKey` |
> | Zero-raw-HTML streaming SSR + single-compile CSS | **Implemented** | `AmpersandDocument`, `AmpersandThemeBundle`, `ReactiveStreamingSSR`, `AmpersandHTTP`, `EsperluetteHTML` (`canvas`/`template`/`fieldLabel`) |
> | Compile-time security & hydration boundaries | **Implemented** | `ClientProjection`, `NormalizedEntityGraph`, `Capability`, `Authorized<Cap>`, `CapabilityAuthority` |
> | Offline-first HLC sync & binary WS telemetry | **Implemented** | `HybridLogicalClock`, `OptimisticRebaseEngine`, `SyncProtocol`, `SyncWorkerRuntime`, `BinaryWireFrame` |
> | Tier 1 fragment router & unified `@Page(RenderPolicy)` | **Planned** | Future integration bridging static `Site` routes and live `AemiHTTP` handlers in one executable |
>
> See `DocsSite/content/guides/07-ampersand-reactivity.md` through `09-ampersand-sync-security-and-binary.md` and `Examples/06-ampersand-reactive/` for runnable usage.

## Design Principle

Esperluette's baseline invariants remain unchanged:
- **Zero-JS default**: static pages emit `Content-Security-Policy: script-src 'none'`.
- **Compile-time safety**: every route, parent relationship, anchor, alias, localized string, and data contract is checked by the Swift 6.4 compiler.
- **Pure-Swift `Aemi` stack**: `AemiCSS`, `AemiHTML`, `AemiJSON`, `AemiHTTP` (`HTTPClient` + `HTTPServer` + `WebSocket`), `AemiFrontMatter`, `AemiMarkdown`.

Dynamic and SPA capabilities are layered **progressively and per route**, so a static marketing page pays zero bytes of runtime JS while an interactive app route or live search endpoint shares the exact same `Page`, `View`, `DataProvider`, and `SiteStore` abstractions.

---

## Tier 1 — Fragment Navigation (Zero-Hydration SPA Shell)

- Emit optional sibling fragment payloads alongside full standalone `index.html` pages (e.g. `index.frag.json` containing `{ title, canonical, mainHTML, inlineCSS, scripts }`, encoded via `AemiJSON`).
- A tiny fingerprinted navigation script (`< 3 KB`, SRI-pinned, opt-in via `SiteFeatures.fragmentNavigation`) intercepts same-origin `<a>` clicks, fetches the fragment, diffs `<main>` (or triggers `document.startViewTransition`), updates `history.pushState`, and preserves persistent shell chrome (sidebar scroll, audio player, search modal).
- Progressive enhancement: disabling JS or hitting any URL directly serves the identical static HTML document.

## Tier 2 — Compile-Time Typed `@Island` Widgets

```swift
public protocol Island: View {
    associatedtype Props: Codable & Sendable
    static var tagName: String { get }
    static var hydration: IslandHydration { get } // .onLoad | .onVisible | .onIdle | .onInteraction
    static var moduleScript: SiteScript { get }
    var props: Props { get }
}
```

- At render time, `PageRenderer` emits `<es-island name="..." hydrate="visible" data-props="...">` with `AemiJSON` (`escapeHTMLUnsafe = true`) around the Swift-rendered SSR fallback `body`.
- `SiteBuilder` collects referenced islands per route and **automatically attaches each island's `SiteScript` and route-scoped CSP override** (reusing the `0.4.0` `RouteScriptCSP` pipeline in `_headers` and `_worker.js`).
- Islands can be backed by either tiny vanilla ES modules (`< 5 KB`) or optional Embedded Swift → WebAssembly (`.wasm`) modules sharing Swift data models between build and browser.

## Tier 3 — Per-Route `RenderPolicy` & Unified `AemiHTTP` Server Mode

Extend `@Page` with a compile-time `RenderPolicy`:

```swift
public enum RenderPolicy: Sendable, Hashable {
    case `static`                        // default: emitted to dist/ at build time
    case dynamic                         // rendered per request on AemiHTTP HTTPServer / Edge Worker
    case isr(ttlSeconds: Int)            // static HTML + stale-while-revalidate refresh
    case spaShell(fallbackPattern: String) // static shell mounting client-side dynamic subroutes
}
```

- **Unified Binary (`esperluette serve --mode hybrid`)**: compiles the exact same `@main struct MySite: Site` target into an `AemiHTTP.HTTPServer` binary that:
  1. Serves `.static` routes directly from pre-built `dist/` with `.zst`/`.br`/`.gz` sidecars and `ETag` caching.
  2. Executes `.dynamic` `Page` routes live per request using the same `PageRenderer`, `DataProvider`, and `RouteContext` (plus request-scoped `@Environment(\.httpRequest)`).
  3. Revalidates `.isr` routes in the background using `ProviderCacheStorage` + `PersistentBuildCache`.
- **Cloudflare Pages + Worker Hybrid**: `.static` routes stay on Cloudflare Pages CDN; `.dynamic` routes and typed JSON/HTML fragment endpoints proxy cleanly from `_worker.js` to an `AemiHTTP` origin or Cloudflare Worker handler.

## Tier 4 — Typed Server Actions & Hypermedia / Reactive Client State

Two complementary modes depending on latency & offline requirements:
1. **Hypermedia / Server-Driven SPA (Default Dynamic Mode)**:
   - Typed `SiteAction<Input: Decodable, Output: View>` endpoints over `AemiHTTP` (`POST` or `WebSocket` / SSE streams).
   - Browser receives scoped HTML fragment patches (`data-swap`), keeping business logic, auth, and validation 100% in Swift with strict CSP and minimal client JS.
2. **Client-Side SwiftWasm / Signals SPA (Offline-First App Routes)**:
   - Reserved for compute-heavy offline tools (interactive editors, local doc search, canvas apps) mounted inside a `.spaShell` route or `@Island`.

## Proposed Rollout Order

1. **`0.8.0`**: Typed `Island` protocol + `AemiJSON` props + automatic per-route `SiteScript` / CSP scoping.
2. **`0.9.0`**: `RenderPolicy` + unified `AemiHTTP.HTTPServer` hybrid runtime (`.static` + `.dynamic` + `.isr`).
3. **`0.10.0`**: Typed `SiteAction` HTML fragment/SSE updates + optional Tier 1 fragment router.
