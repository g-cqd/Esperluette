---
title: "Getting Started"
summary: "Scaffold a Swift 6.4 site, run zero-recompile dev builds, and audit emitted output."
order: 1
category: "Fundamentals"
---
Esperluette sites are ordinary Swift 6.4 executables. Every page, stylesheet rule, localized string, and internal link is checked by the Swift compiler before a single byte of HTML is emitted.

## Installation & Scaffolding

Scaffold a bilingual project with the bundled CLI, or add `Esperluette` directly to your `Package.swift`.

```bash
esperluette init my-site --locales en,fr
cd my-site
esperluette dev
```

### Package Manifest

```swift
// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "MySite",
    defaultLocalization: "en",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(url: "https://github.com/g-cqd/Esperluette.git", from: "0.8.0")
    ],
    targets: [
        .executableTarget(
            name: "Site",
            dependencies: [.product(name: "Esperluette", package: "Esperluette")],
            resources: [.process("Resources/Localizable.xcstrings")],
            plugins: [.plugin(name: "EsperluetteLocalizationPlugin", package: "Esperluette")]
        )
    ]
)
```

## Macros & Result Builders

Every Esperluette attribute is a concise Swift-idiomatic 1-word declaration (plus SwiftUI's `@ViewBuilder`):

| Attribute | Purpose |
| --- | --- |
| `@Page` | Declares a validated clean route, nested child (`parent:`), dynamic child, or HTTP error page (`error: .notFound`) |
| `@Routes` | Root route builder on `Site.routes` enforcing `Parent == NoParent` |
| `@Subroutes` | Child route builder inside `.children { ... }` enforcing `Child.Parent == Parent` |
| `@Stores` / `@Store` | Registers concurrent `SiteStore` providers on `Site.stores` and reads them with zero prop drilling |
| `@Artifacts` | Registers post-build static copies, OpenGraph PNGs, RSS/Atom feeds, PDFs, and custom exports |
| `@Tokens` | Synthesizes compile-time checked `CSSClass` tokens |
| `@Component` / `@Style` | Scopes view CSS classes and auto-collects co-located `StyleSheet` rules |
| `@Entry` / `@Environment` | Declares and reads typed `EnvironmentValues` entries |

## Zero-Recompile Dev Loop

`esperluette dev` partitions watched paths into two buckets:

| Change Category | Watched Paths | Action |
| --- | --- | --- |
| Swift & Catalogs | `Sources/`, `Plugins/`, `Package.swift`, `*.xcstrings` | Recompiles debug binary via `swift build` |
| Content & Data | `content/`, `_posts/`, `_data/`, `assets/`, custom `SiteStore` paths | Invokes compiled debug binary directly |

> **Tip:** Registered `SiteStore` providers automatically publish their `watchedPaths` into `.esperluette/watch-paths.json`, so custom folders trigger instant rebuilds without recompiling Swift.

## Production Build & Audit

```bash
swift build -c release
.build/release/Site build --output dist
```

Every build validates WHATWG HTML5 conformance, W3C CSS rules, WCAG 2.1 contrast and accessibility labels, and internal link targets, while emitting deterministic `_headers`, `_redirects`, `sitemap.xml`, `robots.txt`, and `llms.txt`. Browse the full source on [GitHub](https://github.com/g-cqd/Esperluette).
