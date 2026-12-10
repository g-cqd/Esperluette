# Esperluette

A Swift 6, SwiftUI-like static site generator built on the [Aemi](https://github.com/g-cqd/Aemi) package family.

## Highlights

- **SwiftUI-like DSL & Environment:** `var body: some View`, `@Environment(\.route | \.localeIdentifier)`, `@Entry` on `EnvironmentValues`, `@Page`, `@StyleTokens`, `@Component` / `@Style`, and `ComponentStyle` superseding.
- **Typed HTML5 + AemiCSS Two-Pass Linker:** compile-time WHATWG HTML5 content models paired with layered `AemiCSS` rules that tree-shake unused selectors, factor shared styles, inline critical rules, and compact class names in `--release` builds.
- **Batteries-Included Publishing:** `ContentCollection` (YAML front matter, draft filtering, reading time, tag grouping), `MarkdownView` with `AemiLexers` syntax highlighting, RSS 2.0 & Atom 1.0 feeds, Xcode 26 `.xcstrings` localization, 1200×630 OpenGraph cards, parallel builds with disk caching, `sitemap.xml`, `robots.txt`, `llms.txt`, Markdown page twins, Agent Discovery, and Cloudflare Pages `_headers`/`_worker.js`.
- **Fast CLI:** `esperluette init` scaffolds a working site in seconds; `esperluette dev` serves locally with file-watching rebuilds.

## Progressive Examples

See [`Examples/README.md`](./Examples/README.md) for five runnable, step-by-step sites:

1. [`Examples/01-hello-world`](./Examples/01-hello-world) — Minimal 1-file site (~35 lines)
2. [`Examples/02-personal-card`](./Examples/02-personal-card) — Multi-page site with `@Environment(\.route)`, `@StyleTokens`, and typed `AemiCSS`
3. [`Examples/03-design-system`](./Examples/03-design-system) — Reusable `@Component` / `@Style` views and `@Entry` `ComponentStyle` overrides
4. [`Examples/04-markdown-blog`](./Examples/04-markdown-blog) — `ContentCollection`, `MarkdownView`, tag pages, JSON-LD, and RSS/Atom feeds
5. [`Examples/05-bilingual-studio`](./Examples/05-bilingual-studio) — Full production EN/FR studio with `.xcstrings`, `BuildDataCache`, `ObfuscatedText`, OpenGraph, and Agent Discovery

## Development

```sh
ESPERLUETTE_DEV=1 ESPERLUETTE_LOCAL_DEPS=1 swift test --disable-xctest
Scripts/verify-examples.sh
.ci/swift-ci run quality
```
