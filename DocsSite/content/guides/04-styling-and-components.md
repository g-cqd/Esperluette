---
title: "Styling, AemiCSS & Interactive HTML"
summary: "Typed CSS cascade layers, @CSSTokens, @Component/@Style, release CSS optimization, and interactive HTML5 elements."
order: 4
category: "Styling"
---
In traditional web projects, CSS lives in separate `.css` files with global string class names. Over time, unused selectors accumulate ("dead CSS"), typos silently fail to apply styles, and specificity battles break layouts unpredictably.

Esperluette writes stylesheets in Swift using **`AemiCSS`**. Every selector, custom property (`CSSVariable<T>`), unit (`1.25.rem`, `12.px`), color, and cascade layer is type-checked alongside the HTML views that reference it.

## Cascade Layers & Typed Tokens

CSS `@layer` rules make precedence explicit: rules in `.tokens` and `.reset` never accidentally override `.components`, and `.overrides` always wins over `.components` without resorting to `!important`.

Declare compile-time checked class tokens with `@CSSTokens(...)` (or `@Tokens(...)`):

```swift
@CSSTokens("card", "card-title", "card-meta")
enum CardTheme {
    enum Vars {
        static let surface = CSSVariable<CSSColor>("--card-surface")
        static let rule = CSSVariable<CSSColor>("--card-rule")
        static let fg = CSSVariable<CSSColor>("--card-fg")
    }

    static var styleSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.tokens) {
                Rule(.root) {
                    set(Vars.surface, #cssColor("#161d26"))
                    set(Vars.rule, #cssColor("#273241"))
                    set(Vars.fg, #cssColor("#edf2f7"))
                }
            }
            Layer(.components) {
                Rule(card) {
                    padding(1.25.rem)
                    border(1.px, .solid, Vars.rule)
                    borderRadius(12.px)
                    background(Vars.surface)
                }
                Rule(cardTitle) {
                    fontWeight(.semibold)
                    color(Vars.fg)
                }
            }
        }
    }
}
```

## Co-Located `@Component` & `@Style`

For reusable UI widgets, you can keep the view and its stylesheet together using `@Component` and `@Style`, and let parent subtrees swap visual variants cleanly via `ComponentStyle` and `@Entry` on `EnvironmentValues` (see `Examples/03-design-system`).

## Release CSS Optimization Pipeline

During release builds (`-c release`), `AemiCSSOptimizer` runs four deterministic passes over the rendered site:

1. **Harvesting:** scans every HTML document produced during the build to see which CSS classes are actually used.
2. **Dead-rule pruning:** removes unused component and syntax-highlighting rules so you ship `0 B` for features you do not use.
3. **Shared vs. inline splitting:** puts multi-page rules into one content-hashed `/assets/s.<hash>.css` stylesheet (cached forever by browsers) and inlines tiny single-page rules with exact `'sha256-...'` CSP hashes.
4. **Class compaction:** rewrites verbose semantic class names (`card-title`) into short deterministic identifiers (`a`, `b`, `c`) consistently across HTML, CSS, and (when using Ampersand) compiled client JavaScript.

- **Typed `@CSSTokens.allTokens`:** Every `@CSSTokens(...)` declaration automatically synthesizes `static let allTokens: [CSSClass]` for passing straight into `AmpersandThemeBundle.compile(...)`.
- **Dynamic class preservation (`AemiCSS 1.3.0`):** Classes in `CSSOptimizationOptions.preservedClasses` stay live and un-renamed across Pass 1 (dead-rule pruning), Pass 3 (shared vs. inline per-page splitting, including `.inlineOnly`), and Pass 4 (`ClassCompactor`). Setting `pruneUnusedRules: false` retains every rule across all pages even in `.inlineOnly` mode.
- **Additive site styles (`SiteConfiguration.additionalStyleSheet`):** Layer site-specific CSS on top of `ThemeStyleSheet.base` via `configuration.additionalStyleSheet = MyTheme.styleSheet` without accidentally replacing the base theme.
- **Ergonomic `AemiCSS` helpers:** `appearance(.none/.auto)`, `aspectRatio(w, h)` / `aspectRatio(Double)`, `border(.none)`, unitless `lineHeight(Double/Int)`, `Active { }`, `Disabled { }`, `Media(.dark/.light/.reducedMotion)`, `cursor(.grab/.grabbing)`, and `Int: CSSValue` (`CSSVariable<Int>`).

> **Using `RenderSession` directly:** If you invoke `EsperluetteHTML` directly (for example in a custom server or `AmpersandDocument`), pass `RenderSession(cssClassMap: bundle.classMap)`. Whenever `cssClassMap` contains a mapping for a non-preserved `CSSClass`, `RenderSession` emits the compacted name automatically.

### Built-In Syntax Highlighting

`CodeHighlightStyleSheet` ships inside `ThemeStyleSheet.base` with a `light-dark(...)` palette covering `tok-kw`, `tok-type`, `tok-fn`, `tok-prop`, `tok-string`, `tok-num`, `tok-attr`, and `tok-comment` — all verified against WCAG 2.1 AA contrast ratios.

## Interactive HTML5 Elements (`EsperluetteHTML`)

Whether you build static forms or reactive Ampersand apps, `EsperluetteHTML` provides typed builders for interactive elements so you never need raw HTML strings:

- **`canvas(id:classes:_:fallback:)`** — renders `<canvas>` for 2D/WebGL/OffscreenCanvas charts with accessible fallback content.
- **`template(id:classes:_:content:)`** — renders inert HTML5 `<template>` skeletons cloned safely on the client via `.content.cloneNode(true)` (zero `innerHTML`).
- **`label { ... }` & `fieldLabel(id:classes:_:content:)`** — renders a wrapping `<label>` containing both label text and its nested `<input>`, `<select>`, or `<textarea>`, binding them for screen readers and click focus without managing manual `for="..."` IDs.
- **`button(type: .button/.submit/.reset, ...)`** — typed leading `type:` parameter matching `input(type:...)`, plus `.type(.button)` on `HTMLAttribute`.
- **`moduleScript(src:)` & `inlineSVG(paths:)`** — typed `<script type="module" src="...">` and inline `<svg>` icon helpers.
- **`HTMLInteractiveSafeView`** — allows non-interactive live/shell primitives (`LiveText`, `ShellHole`) directly inside `<a>` and `<button>`, and `@HTMLFlowBuilder` accepts `[HTMLTreeEntry]` helpers directly without `HTMLFlow(...)` wrapping.
- **Form, ARIA & Popover `HTMLAttribute` helpers** — `.step("0.01")`, `.min("0")`, `.max("100")`, `.autocomplete("off")`, `.ariaLabel("...")`, `.role(.grid)` / `.gridcell` / `.row` / `.columnheader`, `.popover()`, and `.popoverTarget("id")`.

```swift
form(id: "order-form") {
    label(classes: [OrderTheme.field]) {
        span("Limit Price (USD)")
        input(type: "number", id: "ord-price", .step("0.01"), .min("0"), .autocomplete("off"))
    }
    button(type: .submit, .ariaLabel("Place order")) { "Submit" }
    canvas(id: "chart-canvas", classes: [OrderTheme.canvas])
}
```
