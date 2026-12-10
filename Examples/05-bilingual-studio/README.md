# 05 · Bilingual Studio (Production EN/FR Site)

A full production architecture modeled after real Esperluette sites (`aemi.studio` and `gcqd.fr`): bilingual localization, JSON build-cache data loading, contact obfuscation, OpenGraph cards, Agent Discovery, SVG optimization, and Cloudflare Pages output.

## What you learn
- Xcode 26 `.xcstrings` String Catalog localization with `EsperluetteLocalizationPlugin` (type-safe `L10n` symbols, CLDR plurals, and French U+202F narrow no-break spaces)
- Bilingual routing (`/` + `/fr/`, `/projects` + `/fr/projects`) with automatic `hreflang` alternates
- `SiteBrandLink(mode: .chevronBack)` and `SiteLocaleSwitcher.englishFrench()` reading `@Environment(\.route)`
- Caching external JSON snapshots across pages & artifacts via `context.loadJSON(_:from:)`
- Protecting contact info from naive scrapers with `ObfuscatedText` (CSS pseudo-element rendering + valid CSP hash)
- Generating 1200×630 OpenGraph cards, Cloudflare Pages `_headers`/`_worker.js`, `AgentDiscoveryConfig` (`.well-known/api-catalog`, `mcp/server-card.json`, `agent-skills`), and `optimizeSVGs: true`

## Run
```sh
swift run -c release Site build --output dist
swift run Site dev
```
