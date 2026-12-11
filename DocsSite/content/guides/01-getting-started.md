---
title: "Getting Started"
summary: "Scaffold a Swift 6.4 site, run zero-recompile dev builds, and audit output."
order: 1
category: "Fundamentals"
---
Create a new site with the bundled CLI or add `Esperluette` directly to your `Package.swift`.

```bash
esperluette init my-site --locales en,fr
cd my-site
esperluette dev
```

## Zero-Recompile Dev Loop

`esperluette dev` watches Swift sources (`Sources/`, `Package.swift`, `*.xcstrings`) separately from content and data files (`content/`, `_posts/`, `_data/`, `assets/`, plus any custom `SiteStore` `watchedPaths` written to `.esperluette/watch-paths.json`). Editing Markdown, JSON, YAML, TOML, or SVGs invokes the already-compiled debug binary directly without waiting on `swift build`.

## Production Build & Audit

```bash
swift build -c release
.build/release/Site build --output dist
```

Every build validates WHATWG HTML5 conformance, W3C CSS rules, WCAG 2.1 contrast and accessibility labels, internal link targets, and emits deterministic `_headers`, `_redirects`, `sitemap.xml`, `robots.txt`, and `llms.txt`.
