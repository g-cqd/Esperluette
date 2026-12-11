---
title: "Localization & Media Pipeline"
summary: "Xcode 26 .xcstrings, EsperluetteLocalizationPlugin, ImagePipeline LQIP, and SVG optimization."
order: 5
category: "Platform"
---
## Compile-Time String Catalogs

Add `Localizable.xcstrings` and enable `EsperluetteLocalizationPlugin` in `Package.swift`. Every key generates a strongly typed `LocalizedResource` symbol usable in `Text(.navGuides)`, `PageMetadata(title: .metaHomeTitle, description: .metaHomeDescription)`, and `.ariaLabel(.localized(.a11ySiteNavigation))` with automatic French narrow no-break space (`U+202F`) typography and CLDR plural rules.

## Images, LQIP & SVGs

- `ImagePipeline` probes dimensions, extracts 3-shape SVG LQIP palettes (`ImageLQIPExtractor`), and transcodes responsive `.jxl` / `.avif` / `.webp` variants when local encoders are installed.
- `SiteFeatures(optimizeSVGs: true, svgPreset: .tight)` optimizes both inline `<svg>` elements and emitted `.svg` files using a persistent `.esperluette/cache` disk cache without mutating source assets.
