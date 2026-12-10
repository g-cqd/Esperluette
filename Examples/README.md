# Esperluette Examples

Five progressive, self-contained Swift packages showing how to build static sites with **Esperluette** — starting from a single 25-line file and scaling up to a bilingual production site with localization, feeds, OpenGraph cards, and Agent Discovery.

Every example compiles cleanly with Swift 6 strict concurrency and passes `SiteAuditor` with **0 findings**.

## Learning Path

| Step | Example | Size | Concepts Introduced |
| --- | --- | --- | --- |
| **01** | [`01-hello-world`](./01-hello-world) | 1 file (~35 lines) | `@main struct …: Site`, `SiteConfiguration`, `@Page("/")`, `SiteShell`, HTML5 shorthands, zero-config `sitemap.xml` / `robots.txt` / `llms.txt` / `.md` twins |
| **02** | [`02-personal-card`](./02-personal-card) | 3 files | Multi-page routing, `@Environment(\.route)` (`route.href`, `route.isActive`), `@StyleTokens`, typed `AemiCSS` `StyleSheet` with `Layer(.overrides)`, `SiteLedgerSection`, auto-staged `assets/` |
| **03** | [`03-design-system`](./03-design-system) | 3 files | `@Component` + `@Style` co-located CSS, `ComponentStyle` + `@Entry` on `EnvironmentValues` for per-subtree restyling, `.class(when:_:)`, `SiteScrollRail`, inline `SVGNode` |
| **04** | [`04-markdown-blog`](./04-markdown-blog) | 3 files + 3 posts | `ContentCollection` (YAML front matter, draft filtering, reading time, tag grouping), `MarkdownView` + `AemiLexers` syntax highlighting, dynamic post/tag routes, `SchemaBlogPosting` JSON-LD, RSS 2.0 (`feed.xml`) & Atom 1.0 (`atom.xml`) |
| **05** | [`05-bilingual-studio`](./05-bilingual-studio) | 3 files + `.xcstrings` + JSON | Bilingual EN/FR routing + `hreflang`, Xcode 26 `.xcstrings` String Catalog + `EsperluetteLocalizationPlugin` (CLDR plurals & French typography), `SiteBrandLink` & `SiteLocaleSwitcher`, `context.loadJSON` caching, `ObfuscatedText`, 1200×630 OpenGraph cards, `AgentDiscoveryConfig`, Cloudflare Pages `_headers`/`_worker.js`, `optimizeSVGs` |

## Running an Example

```sh
cd Examples/01-hello-world
swift run Site build --output dist   # Build static output into dist/
swift run Site dev                   # Local dev server with file-watching rebuilds
```

For production builds with AemiCSS class compaction:

```sh
swift run -c release Site build --output dist
```

## Verifying All Examples

From the repository root:

```sh
Scripts/verify-examples.sh
```

This builds and executes every example into a temporary directory and checks that each produces valid HTML, CSS, feeds, Markdown twins, and **0 `SiteAuditor` findings**.

## Starting Your Own Site

Use the built-in scaffolding command to create a fresh project pinned to `Esperluette`:

```sh
swift run esperluette init my-site --host my-site.example.com
```
