# 06 · Ampersand Live Task Board

A fast, single-binary live web app built with **EsperluetteHTML** + **Ampersand** + **AemiCSS** + **AemiHTTP**.

Zero Node.js, zero `node_modules`, zero raw HTML/CSS strings, zero `innerHTML` sinks, and built-in **Hot Reload** (`AMPERSAND_DEV=1` / `esperluette dev --live`).

## What This Example Demonstrates

1. **Single-compile CSS (`BoardTheme.swift`):** `AmpersandThemeBundle.compile` optimizes and compacts CSS once at startup.
2. **Compile-time DTOs & permissions (`BoardModels.swift`):** `ClientProjection` blocks private server fields from page HTML; `Authorized<ManageTasksCapability>` enforces access control at compile time.
3. **Concise live Swift views (`BoardPage.swift`):** `Signal`, `Derived` with Swift string interpolation (`"\(openCount) open"`), `LiveText`, `LiveToggle`, and single-definition `LiveList` (`row.text`, `row.pill`, `row.actionButton`) — zero manual `ir.signals` lists and zero duplicated slot arrays.
4. **Fast zero-copy responses, streaming & Hot Reload (`AppMain.swift`):** pre-compiled JS/CSP headers, fast contiguous `[UInt8]` responses on `/`, streaming `AsyncSlot` on `/stream`, and SSE CSS HMR + auto-reload on `/__amp_hmr`.

## Run It

```sh
cd Examples/06-ampersand-live-board
swift run App --verify                                      # Headless self-check
swift run App                                               # Live server at http://127.0.0.1:8080/
swift run --package-path ../.. esperluette dev --live --target App --port 8080   # Dev mode with Hot Reload
```
