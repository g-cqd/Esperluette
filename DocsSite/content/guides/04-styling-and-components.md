---
title: "Styling with AemiCSS & Components"
summary: "Typed CSS layers, @Tokens, @Component/@Style, dead-rule pruning, and class compaction."
order: 4
category: "Styling"
---
Esperluette renders stylesheets exclusively through `AemiCSS`, keeping every selector, custom property, color-mix expression, and media query type-checked in Swift.

## Scoped Tokens & `@Component`

Declare compile-time checked class tokens with `@Tokens(...)` or `@CSSTokens(...)`, or co-locate styles directly on a `View` with `@Component` and `@Style`:

```swift
@CSSTokens("card", "card-title", "card-meta")
enum CardTheme {
    static var styleSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(card) {
                    padding(1.25.rem)
                    border(1.px, .solid, .var(ThemeVars.rule))
                    borderRadius(12.px)
                    background(ThemeVars.surface)
                }
                Rule(cardTitle) {
                    fontWeight(.semibold)
                    color(ThemeVars.fg)
                }
            }
        }
    }
}
```

## Release CSS Optimization Pipeline

During release builds, `AemiCSSOptimizer` runs four deterministic passes:

1. **Harvesting:** collects every CSS class actually referenced in rendered HTML across all pages.
2. **Dead-rule pruning:** strips unused component and syntax-token rules (`0 B` shipped for features you don't use).
3. **Shared vs. inline splitting:** factors multi-page rules into one content-hashed `/assets/s.<hash>.css` stylesheet and inlines tiny single-page rules with exact `'sha256-...'` CSP hashes.
4. **Class compaction:** rewrites long semantic tokens to compact deterministic identifiers across HTML and CSS.

### Built-In Syntax Highlighting

`CodeHighlightStyleSheet` ships inside `ThemeStyleSheet.base` with an Apple/Xcode-inspired `light-dark(...)` palette covering `tok-kw`, `tok-type`, `tok-fn`, `tok-prop`, `tok-string`, `tok-num`, `tok-attr`, and `tok-comment` — all verified against WCAG 2.1 AA contrast ratios.
