---
title: "Localization & Media Pipeline"
summary: "Xcode 26 .xcstrings, EsperluetteLocalizationPlugin, ImagePipeline LQIP, and SVG optimization."
order: 5
category: "Platform"
---
Esperluette treats multilingual typography and media performance as first-class build steps rather than runtime JavaScript polyfills.

## Compile-Time String Catalogs

Add `Localizable.xcstrings` and enable `EsperluetteLocalizationPlugin` in `Package.swift`. Every catalog key generates a strongly typed `LocalizedResource` symbol:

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

### Typography & Plurals

- Applies French narrow no-break spaces (`U+202F`) automatically before `:`, `;`, `!`, `?`, and inside guillemets.
- Resolves English and French CLDR plural categories (`zero`, `one`, `other`) and typed interpolation arguments (`%lld`, `%@`).
- Decodes `.xcstrings` catalogs cleanly through `AemiJSON` on both macOS and Linux.

## Images, LQIP & SVG Optimization

### Automatic `ImagePipeline`

`ImagePipeline` probes intrinsic dimensions, extracts 3-shape SVG LQIP palettes (`ImageLQIPExtractor` via pure-Swift PNG decoding, SVG color extraction, or `ImageIO` on Apple platforms), and transcodes responsive `.jxl`, `.avif`, and `.webp` variants when local encoders are available.

### Persistent SVG Optimization

Enable `SiteFeatures(optimizeSVGs: true, svgPreset: .tight)` to optimize both inline `<svg>` elements and emitted `.svg` files using a content-addressed `.esperluette/cache` disk cache without ever mutating source files.
