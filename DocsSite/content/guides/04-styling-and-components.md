---
title: "Styling with AemiCSS & Components"
summary: "Typed CSS layers, @StyleTokens, @Component/@Style, dead-rule pruning, and class compaction."
order: 4
category: "Styling"
---
Esperluette renders stylesheets exclusively through `AemiCSS`, keeping every selector, custom property, and media query type-checked in Swift.

## Scoped Tokens & Automatic Tree-Shaking

Declare CSS classes with `@CSSTokens(...)` or `@StyleTokens(...)`, or co-locate styles directly on views with `@Component` and `@Style`.

During release builds, `AemiCSSOptimizer`:
1. Harvests every referenced class name across emitted HTML.
2. Prunes unreferenced rules (`0 B` shipped for unused theme components).
3. Factors shared rules into a single content-hashed stylesheet and inlines tiny page-specific rules with exact `'sha256-...'` CSP hashes.
4. Compacts class names deterministically across HTML and CSS.
