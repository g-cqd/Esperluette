# Threat Model — Esperluette

## Inputs

| Input | Trust | Limit | Tests |
|---|---|---|---|
| Markdown documents & front matter | Semi-trusted (repo content) | Bounded by `AemiMarkdown.MarkdownLimits`; HTML text/attributes escaped via `AemiKernels.copyUntilControlOrAny` | `MarkdownTests`, `Stage1Tests` |
| `.xcstrings` String Catalogs | Semi-trusted (repo content) | Strict `AemiJSON` `Codable`; only versions `1.0` / `1.1` accepted | `LocalizationTests` |
| Rendered HTML5 pages, links & ARD metadata | Emitted to untrusted browsers | 100 KB HTML budget warning; third-party links enforced to `target="_blank" rel="noopener noreferrer"`; strict CSP SHA-256 hashes & Trusted Types; WCAG 2.1/2.5.3/4.1.2 audits | `Stage1Tests`, `PublishAndThemeTests`, `W3CConformanceTests`, `AgentDiscoveryTests` |
| SVG path data & inline SVGs (`SVGOptimizer`) | Semi-trusted / emitted assets | Bounded recursion & Hausdorff error verification against original geometry; symlinks skipped | `SVGOptimizerTests` |
| Local font files (`ProcessFontSubsetter`) | Local trusted files, external binary | Direct `Process` `exec` (no shell), scrubbed `PATH`-only environment, temporary output deleted on exit | `AssetsTests` |

## Trust boundaries

- **Build-time content → browser HTML/CSS:** Every dynamic text and attribute passes through `HTMLWriter`'s SIMD escaper; third-party links are isolated with `rel="noopener noreferrer"`; emitted CSP enforces `require-trusted-types-for 'script'` and SHA-256 hashes for inline styles, Speculation Rules, and progressive-enhancement LQIP reveal.
- **Generator → local filesystem:** All emitted files are written via `AemiIO.AtomicFile.replace` so partial writes never survive a failed build.
- **Generator → subprocesses (`hb-subset`, `pyftsubset`):** No shell invocation; scrubbed environment prevents credential leakage into font tools.
