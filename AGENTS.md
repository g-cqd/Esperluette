# Esperluette — Repository Conventions

- **Toolchain & strictness:** Swift 6.4 (`strictSettings` + `.strictMemorySafety()` on core/CSS/HTML/asset targets), zero warnings, zero `!` / `try!` / `as!` / IUOs / empty `catch` / `[String: Any]`.
- **File layout:** Every source file ≤ 300 lines, one primary top-level type per file, `private` access control by default.
- **Aemi family first:** Never reimplement capabilities already provided by `Aemi` (`AemiKernels`, `AemiDigest`, `AemiIO`, `AemiFileSystem`, `AemiInterner`, `AemiLexers`, `AemiColor`, `AemiProcess`, `AemiTestKit`, `AemiMacroSupport`), `AemiHTML`, `AemiMarkdown`, `AemiJSON`, `AemiHMMML`, `AemiHTTP`, or `AemiURL`. Run `dolly` against sibling family repos when introducing non-trivial helpers.
- **Separation of concerns:** Keep `Esperluette` strictly generic and zero-JS by default (never `@_exported` re-export `Ampersand` from `Esperluette`); keep opt-in reactive primitives in `Ampersand`; default design system belongs in `EsperluetteTheme`; site-specific components live in consuming site repositories.
- **Documentation & examples:** When adding or changing public APIs in `Esperluette` or `Ampersand`, update inline `///` DocC comments, `DocsSite/` guides, `Examples/`, and `THREAT_MODEL.md`, and verify `DocsSite` builds with 0 `SiteAuditor` findings.
- **Quality gates:** Run `swift-format`, `swiftlint --strict`, `deadwood`, `arcleak`, and `dolly` locally; `litmus` runs in CI via `swift-ci`.
