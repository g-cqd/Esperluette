---
title: Typed Static Sites in Swift 6
date: 2026-04-01
summary: Why compile-time HTML5 content models and pruned CSS make static sites faster to build and safer to evolve.
tags: [swift, architecture]
---

Building a website in Swift means broken links, illegal HTML nesting, and dead CSS rules become **compiler or build-time diagnostics** instead of production surprises.

## A tiny page

```swift
@Page("/")
struct HomePage {
    var metadata: PageMetadata {
        PageMetadata(title: "Hello", description: "My first page.")
    }

    var body: some View {
        SiteShell { a("Home", href: "/") } content: {
            h1("Hello, Swift!")
        }
    }
}
```

## What ships automatically

| Artifact | Purpose |
| --- | --- |
| `sitemap.xml` | Sectioned crawl map with `lastmod` |
| `robots.txt` | Crawler rules + Content-Signal directives |
| `llms.txt` + `.md` | Clean Markdown twins for readers & AI agents |
| `feed.xml` / `atom.xml` | Standards-compliant syndication feeds |

Every post also supports bidirectional footnotes[^1].

[^1]: Footnotes automatically get jump-back links and accessible `aria-label`s.
