# 04 · Markdown Blog (ContentCollection, Syntax Highlighting, Tags & Feeds)

A complete content-driven publication powered by `ContentCollection`, `MarkdownView`, `AemiLexers`, and built-in RSS 2.0 + Atom 1.0 syndication.

## What you learn
- Loading a directory of Markdown posts with YAML front matter via `ContentCollection.load(from:in:routePrefix:)`
- Automatic draft filtering (`draft: true` is excluded from production builds), newest-first date sorting, and reading-time estimates
- Generating dynamic article routes (`/posts/<slug>`) and tag archive routes (`/tags/<tag>`) from a single cached collection
- Rendering Markdown with `MarkdownView` (GFM tables, footnotes, and `AemiLexers` Swift syntax highlighting)
- Emitting JSON-LD `SchemaBlogPosting` structured data per article
- Publishing `/feed.xml` (RSS 2.0) and `/atom.xml` (Atom 1.0) via `SiteArtifact.rssFeed` and `SiteArtifact.atomFeed`

## Run
```sh
swift run -c release Site build --output dist
swift run Site dev
```
