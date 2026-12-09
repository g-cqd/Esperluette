# Threat Model — Esperluette

## Inputs

Esperluette is a build-time static site generator and local development server (`127.0.0.1`).

| Input | Trust level | Boundary & Mitigation |
|---|---|---|
| Markdown posts, front matter, `.xcstrings`, JSON data snapshots | Semi-trusted / potentially malformed | Parsed via bounded `AemiMarkdown` (`MarkdownLimits`) and strict `Codable` via `AemiJSON`; unknown `.xcstrings` versions rejected (`StringCatalogError.unsupportedVersion`); HTML text and attributes escaped through `AemiKernels.copyUntilControlOrAny`. |
| HTML5 output & third-party links | Emitted to untrusted browsers | Audited by `SiteAuditor` via `AemiHTML.HTMLParser`; every third-party/cross-domain `<a>` receives `target="_blank" rel="noopener noreferrer"`; strict CSP `_headers` with computed SHA-256 hashes (no `unsafe-inline` scripts). |
| External font subsetters (`hb-subset`, `pyftsubset`) | Local subprocess | Invoked via direct `Process` `exec` (zero shell interpolation), scrubbed `PATH`-only environment, temporary files removed via `defer`. |
| Local dev server (`esperluette serve`) | Loopback HTTP (`127.0.0.1`) | Strictly bound to `127.0.0.1`; `FileResponder` canonicalizes paths under `RootDirectory` (prevents traversal); `LiveReloadMiddleware` rejects non-loopback `Origin` headers. |
| Atomic file output | Build directory | Written via `AemiIO.AtomicFile.replace` so failed builds never leave truncated artifacts. |

## Verification

- `Stage1Tests.simdEscaping`, `externalLinksPolicy`, `obfuscatedContact`
- `LocalizationTests.auditAndHostileInputs`
- `PublishAndThemeTests.auditorDetectsViolations`, `fullSiteBuildHeadersAndSEO`
- `arcleak analyze --strict` + `arcleak obligations --strict`, `deadwood`, `fcheck`, `dolly`, `swiftlint --strict`, and `litmus` mutation testing in CI.
