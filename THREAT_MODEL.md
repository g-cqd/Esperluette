# Threat Model — Esperluette

## Inputs

| Input | Trust | Limit | Tests |
|---|---|---|---|
| Markdown documents & front matter | Semi-trusted (repo content) | Bounded by `AemiMarkdown.MarkdownLimits`; HTML text/attributes escaped via `AemiKernels.copyUntilControlOrAny` | `MarkdownTests.markdownFootnotesAndAbbreviations`, `Stage1Tests.simdEscaping` |
| `.xcstrings` String Catalogs | Semi-trusted (repo content) | Strict `AemiJSON` `Codable`; only versions `1.0` / `1.1` accepted | `LocalizationTests.auditAndHostileInputs` |
| Rendered HTML5 pages & links | Emitted to untrusted browsers | 100 KB HTML budget warning; every third-party/cross-domain link enforced to `target="_blank" rel="noopener noreferrer"`; strict CSP SHA-256 hashes | `Stage1Tests.externalLinksPolicy`, `PublishAndThemeTests.auditorDetectsViolations` |
| Local font files (`ProcessFontSubsetter`) | Local trusted files, external binary | Direct `Process` `exec` (no shell), scrubbed `PATH`-only environment, temporary output deleted on exit | `AssetsTests.fontThinningPipeline` |
| Local dev server requests (`esperluette serve`) | Loopback (`127.0.0.1`) | Strictly loopback-bound; `FileResponder` canonicalizes paths inside root; `LiveReloadMiddleware` rejects non-loopback `Origin` | `AemiHTTP` `FileResponder` / `LiveReloadMiddleware` suites |

## Trust boundaries

- **Build-time content → browser HTML/CSS:** Every dynamic text and attribute passes through `HTMLWriter`'s SIMD escaper; third-party links are isolated with `rel="noopener noreferrer"`; emitted CSP allows `'none'` by default with SHA-256 hashes for inline styles and Speculation Rules only.
- **Generator → local filesystem:** All emitted files are written via `AemiIO.AtomicFile.replace` so partial writes never survive a failed build.
- **Generator → subprocesses (`hb-subset`, `pyftsubset`):** No shell invocation; scrubbed environment prevents credential leakage into font tools.
