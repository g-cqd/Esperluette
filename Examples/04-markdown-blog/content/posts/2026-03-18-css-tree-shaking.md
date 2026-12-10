---
title: Two-Pass CSS Tree-Shaking with AemiCSS
date: 2026-03-18
summary: How Esperluette probes every rendered DOM tree before pruning unused rules and compacting selectors.
tags: [css, performance]
---

Most static sites ship one monolithic stylesheet where half the selectors are never matched on the current page.

Esperluette runs a **two-pass build**:

1. **Probe pass:** renders every page in parallel and collects the exact tags, classes, IDs, attributes, and co-located `@Component` styles present in the DOM.
2. **Emit pass:** prunes unused rules, factors shared rules into one content-hashed stylesheet, inlines page-specific CSS, and compacts class names to 1–2 letters in `--release` builds.

```swift
@StyleTokens("post-meta", "tag-pill")
enum BlogTokens {}
```
