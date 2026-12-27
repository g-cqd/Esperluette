# Threat Model — Esperluette & Ampersand

## Inputs

| Input | Trust | Limit / Mitigation | Tests |
| --- | --- | --- | --- |
| Markdown documents & front matter | Semi-trusted (repo content) | Bounded by `AemiMarkdown.MarkdownLimits`; HTML text/attributes escaped via `AemiKernels.copyUntilControlOrAny` | `MarkdownTests`, `Stage1Tests` |
| `.xcstrings` String Catalogs | Semi-trusted (repo content) | Strict `AemiJSON` `Codable`; only versions `1.0` / `1.1` accepted | `LocalizationTests` |
| Rendered HTML5 pages, links & ARD metadata | Emitted to untrusted browsers | 100 KB HTML budget warning; third-party links enforced to `target="_blank" rel="noopener noreferrer"`; strict CSP SHA-256 hashes & Trusted Types; WCAG 2.1/2.5.3/4.1.2 audits | `Stage1Tests`, `PublishAndThemeTests`, `W3CConformanceTests`, `AgentDiscoveryTests` |
| SVG path data & inline SVGs (`SVGOptimizer`) | Semi-trusted / emitted assets | Bounded recursion & Hausdorff error verification against original geometry; symlinks skipped | `SVGOptimizerTests` |
| Local font files (`ProcessFontSubsetter`) | Local trusted files, external binary | Direct `Process` `exec` (no shell), scrubbed `PATH`-only environment, temporary output deleted on exit | `AssetsTests` |
| `NormalizedEntityGraph` hydration JSON (`Ampersand`) | Server DTOs → browser `<script type="application/json">` | Compile-time `ClientProjection` boundary blocks internal server models; `AemiHTML.HTMLScriptEscape` neutralizes `</script>`, `<script`, and `<!--` breakouts | `AmpersandTests` |
| Compiled client JS & runtimes (`Ampersand`) | Server IR → browser ES module & Dedicated Worker | Zero `innerHTML` / `outerHTML` / `eval` / `Function` sinks; deterministic SHA-256 SRI & CSP hashes; Trusted Types policy `esperluette` restricts Worker URLs to `/assets/js/` | `AmpersandTests` |
| Privileged HTTP / reactive actions (`Ampersand`) | Untrusted browser HTTP requests | Unforgeable `Authorized<Cap>` (`fileprivate init`) minted exclusively through `CapabilityAuthority.authorize`; streaming & asset headers enforce `X-Frame-Options: DENY`, `nosniff`, `CORP: same-origin`, `COOP: same-origin`, and optional `COEP: require-corp` | `AmpersandTests` |
| Offline sync mutations (`OptimisticRebaseEngine`) | Untrusted / retried client batches | Strict `mutationID` idempotency; deterministic HLC total ordering (`HybridLogicalClock`); explicit `SyncConflict` audit records on concurrent same-field edits | `AmpersandTests` (500-trial fuzz) |
| Binary WebSocket frames (`BinaryWireFrame`) | Network frames | Fixed 16-byte little-endian header bounds-checked by `readHeader` before payload reads; unknown frame kinds rejected (`nil`) | `AmpersandTests` |
| Static `.wasm` assets (`SiteAsset.wasm`) & client WASM compute (`LiveStmt.invokeWasm`) | Build-time binary assets → browser `WebAssembly.instantiateStreaming` | Content-hashed under `/assets/wasm/*.<hash>.wasm` with `application/wasm` MIME header; `'wasm-unsafe-eval'` scoped strictly to opting-in routes while global `/*` remains `script-src 'none'`; zero `eval`/`Function`/`innerHTML` | `WasmAndStyledPageTests`, `AmpersandTests` |
| Highlighted code editor (`LiveCodeEditor`) | Untrusted user text input in `<textarea>` | Overlay painted strictly via `DocumentFragment`, `createElement("span")`, and `textContent` (`replaceChildren`) — zero `innerHTML`/`outerHTML`; sticky (`y`-flag) tokenizer with `O(n)` single-pass scan | `WasmAndStyledPageTests`, `AmpersandTests` |

## Trust Boundaries

- **Build-time content → browser HTML/CSS (`Esperluette`):** Every dynamic text and attribute passes through `HTMLWriter`'s SIMD escaper; third-party links are isolated with `rel="noopener noreferrer"`; emitted CSP enforces `script-src 'none'` by default, `require-trusted-types-for 'script'`, and exact SHA-256 hashes for inline styles and opt-in scripts.
- **Server domain state → browser DOM/Worker (`Ampersand`):** Only types explicitly conforming to `ClientProjection` may enter `NormalizedEntityGraph`; privileged domain methods require an unforgeable `Authorized<Cap>` token; client DOM updates use exclusively `textContent`, `classList.toggle`, `setAttribute`, `<template>.content.cloneNode(true)`, and `document.adoptNode` — never `innerHTML`.
- **Generator → local filesystem:** All emitted static files are written via `AemiIO.AtomicFile.replace` so partial writes never survive a failed build.
- **Generator → subprocesses (`hb-subset`, `pyftsubset`):** No shell invocation; scrubbed environment prevents credential leakage into font tools.
