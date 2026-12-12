---
title: "Localization & Media Pipeline"
summary: "Compile-time .xcstrings String Catalogs, CLDR plurals, French typography, ImagePipeline LQIP, and SVG optimization."
order: 5
category: "Platform"
---
Many websites ship megabytes of JavaScript just to translate UI labels or lazy-load blurred image placeholders. Esperluette handles localization, typography, responsive images, font subsetting, and SVG optimization at **build time** in Swift so visitors receive fast, self-contained HTML and media.

## Compile-Time String Catalogs (`.xcstrings`)

Add a standard Xcode 26 `Localizable.xcstrings` file to your target's resources and enable `EsperluetteLocalizationPlugin` in `Package.swift`. The build plugin generates a strongly typed `LocalizedResource` symbol for every catalog key:

```swift
@Page("/guides")
struct GuidesIndexPage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: .metaGuidesTitle, description: .metaGuidesDescription)
    }

    var body: some View {
        h1 { Text(.navGuides) }
    }
}
```

Because each key is a Swift static member (like `.navGuides` or `.docsReadMinutes(Int64(minutes))`), mistyping a localization key or passing the wrong interpolation type fails at compile time.

### Typography & Plurals

- **French micro-typography:** inserts narrow no-break spaces (`U+202F`) automatically before `:`, `;`, `!`, `?`, and inside French guillemets (`« … »`) so punctuation never wraps awkwardly onto a new line.
- **CLDR plural rules:** resolves English and French plural categories (`zero`, `one`, `other`) with typed interpolation arguments (`%lld`, `%@`).
- **Cross-platform decoding:** parses `.xcstrings` catalogs cleanly via `AemiJSON` on both macOS and Linux (no Apple-only runtime required).

## Images, LQIP & Font Subsetting

### Automatic `ImagePipeline`

A major cause of layout jumps (Cumulative Layout Shift) on the web is `<img>` tags without explicit `width` and `height`. `ImagePipeline` handles this automatically:

- Probes intrinsic pixel dimensions from source images and injects them into rendered markup.
- Extracts lightweight 3-shape SVG Low-Quality Image Placeholders (**LQIP**) via `ImageLQIPExtractor` (using pure-Swift PNG decoding, SVG palette extraction, or `ImageIO` on Apple platforms) so images fade in cleanly with zero layout shift.
- Transcodes responsive `.jxl`, `.avif`, and `.webp` variants when local encoders are available.

### Persistent SVG Optimization

Enable `SiteFeatures(optimizeSVGs: true, svgPreset: .tight)` to optimize both inline `<svg>` elements and emitted `.svg` files. Esperluette's `SVGOptimizer` simplifies redundant path commands while mathematically verifying the Hausdorff geometric error against the original curves, caching results in `.esperluette/cache` without ever modifying your source files.
