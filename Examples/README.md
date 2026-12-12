# Esperluette Examples

Six progressive, self-contained Swift 6.4 packages showing how to build with **Esperluette** — starting from a single 35-line zero-JavaScript static site, scaling up to a bilingual production site with localization and Agent Discovery, and stepping into opt-in tierless reactivity with **Ampersand**.

Every static example passes `SiteAuditor` with **0 findings**, and the Ampersand example passes its built-in SSR, CSS coherence, capability-gate, and HLC rebase self-check.

## Learning Path

| Step | Example | Scope | Concepts Introduced |
| --- | --- | --- | --- |
| **01** | [`01-hello-world`](./01-hello-world) | `Esperluette` (0 B JS) | `@main struct …: Site`, `SiteConfiguration`, `@Page("/")`, `SiteShell`, HTML5 shorthands, zero-config `sitemap.xml` / `robots.txt` / `llms.txt` / `.md` twins |
| **02** | [`02-personal-card`](./02-personal-card) | `Esperluette` (0 B JS) | Multi-page routing, `@Environment(\.route)` (`route.href`, `route.isActive`), `@Tokens`, typed `AemiCSS` `StyleSheet` with `Layer(.overrides)`, `SiteLedgerSection`, auto-staged `assets/` |
| **03** | [`03-design-system`](./03-design-system) | `Esperluette` (0 B JS) | `@Component` + `@Style` co-located CSS, `ComponentStyle` + `@Entry` on `EnvironmentValues` for per-subtree restyling, `.class(when:_:)`, `SiteScrollRail`, inline `SVGNode` |
| **04** | [`04-markdown-blog`](./04-markdown-blog) | `Esperluette` (0 B JS) | `ContentCollection` (YAML front matter, draft filtering, reading time, tag grouping), `MarkdownView` + `AemiLexers` syntax highlighting, dynamic post/tag routes, `SchemaBlogPosting` JSON-LD, RSS 2.0 (`feed.xml`) & Atom 1.0 (`atom.xml`) |
| **05** | [`05-bilingual-studio`](./05-bilingual-studio) | `Esperluette` (0 B JS) | Bilingual EN/FR routing + `hreflang`, Xcode 26 `.xcstrings` String Catalog + `EsperluetteLocalizationPlugin` (CLDR plurals & French typography), `SiteBrandLink` & `SiteLocaleSwitcher`, `context.loadJSON` caching, `ObfuscatedText`, 1200×630 OpenGraph cards, `AgentDiscoveryConfig`, Cloudflare Pages `_headers`/`_worker.js`, `optimizeSVGs` |
| **06** | [`06-ampersand-live-board`](./06-ampersand-live-board) | `Ampersand` (opt-in live UI) | `AmpersandThemeBundle`, `Signal` / `Derived` + string interpolation, `AmpersandDocument.render`, `LiveText`, `LiveToggle`, `LiveList` (`KeyPath`-checked rows), `ClientProjection` + `NormalizedEntityGraph`, `Authorized<Cap>` RBAC, `AmpersandStream`, `AmpersandHTTP`, `AmpersandHotReload` |

## Running a Static Example (01–05)

```sh
cd Examples/01-hello-world
swift run Site build --output dist   # Build static output into dist/
swift run Site dev                   # Local dev server with file-watching rebuilds
```

For production builds with `AemiCSS` class compaction:

```sh
swift run -c release Site build --output dist
```

## Running the Ampersand Live Example (06)

```sh
cd Examples/06-ampersand-live-board
swift run App --verify                                      # Headless self-check
swift run App                                               # Live server at http://127.0.0.1:8080/
swift run --package-path ../.. esperluette dev --live --target App --port 8080   # Dev mode with Hot Reload
```

## Verifying All Examples

From the repository root:

```sh
Scripts/verify-examples.sh
```

This builds and executes every static example into a temporary directory (checking HTML, CSS, feeds, Markdown twins, and **0 `SiteAuditor` findings**), runs `06-ampersand-reactive --verify`, and builds `DocsSite`.

## Starting Your Own Site

Use the built-in scaffolding command to create a fresh project pinned to `Esperluette`:

```sh
swift run esperluette init my-site --host my-site.example.com
```
