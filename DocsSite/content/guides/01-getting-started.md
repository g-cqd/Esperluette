---
title: "Getting Started"
summary: "How Esperluette turns Swift 6.4 into zero-JS static sites, when to add Ampersand, and your first build."
order: 1
category: "Fundamentals"
---
If you are new to web development or static site generators, the core idea is straightforward: instead of hand-writing HTML and CSS files (or running a server on every page visit), you write an ordinary **Swift 6.4 program**. When that program runs, it writes plain `.html`, `.css`, `.xml`, and `.json` files into an output folder (`dist/`) that any static web host can serve directly.

Because your pages, links, CSS classes, and translations are Swift types rather than loosely typed strings, the Swift compiler catches broken internal links, invalid HTML nesting, misspelled class names, and missing translations **before a single file is written**.

## Esperluette vs. Ampersand

This repository exports two complementary library products so you only pay for what your project needs:

| Product | What It Produces | JavaScript Shipped | Best For |
| --- | --- | --- | --- |
| **`Esperluette`** | Static HTML5, compacted `AemiCSS`, feeds, search index, `sitemap.xml`, `llms.txt` | **0 bytes** (`script-src 'none'`) | Blogs, documentation, portfolios, marketing sites, studio sites |
| **`Ampersand`** (opt-in) | Streaming HTML5 + compiled bindings + 3.7 KB kernel (`es-kernel.js`) | ~4.7 KB gzipped total (typical app) | Dashboards, interactive forms, live WebSocket feeds, offline-first web apps |

Pure static sites import only `Esperluette` and never pull in `Ampersand`. When a project needs live UI updates, keyed lists, or streaming server responses, add `Ampersand` (covered in Guides 7–9, with benchmarks against React + Vite, MERN, and Qwik in Guide 10).

## Installation & Scaffolding

Scaffold a new project with the bundled CLI, or create a Swift package manually:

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
        .package(url: "https://github.com/g-cqd/Esperluette.git", from: "0.11.3")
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

## Your First Site in One File

Every Esperluette site has three building blocks:

1. A `@main` struct conforming to `Site`, which holds global `SiteConfiguration` (title, host, stylesheet, locales) and lists every page in `routes(in:)`.
2. One or more `Page` structs marked with `@Page("/path")`, each supplying `metadata` (title and description for `<head>`) and a `body` written in SwiftUI-style `View` syntax.
3. HTML5 elements (`h1`, `p`, `section`, `a`, `ul`, `li`) whose nesting rules are enforced by Swift's type system — for instance, placing a block-level `<div>` inside an inline `<span>` fails to compile.

```swift
internal import Esperluette

@main
struct HelloSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Hello Esperluette",
            summary: "A minimal zero-JS static site written in Swift 6.4.",
            host: "hello.example.com",
            styleSheet: ThemeStyleSheet.base
        )
    }

    @Routes
    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
    }
}

@Page("/")
struct HomePage: Page {
    var metadata: PageMetadata {
        PageMetadata(
            title: "Hello Esperluette",
            description: "A minimal zero-JS static site written in Swift 6.4."
        )
    }

    var body: some View {
        SiteShell {
            SiteLink(to: HomePage.self) { "Hello Esperluette" }
        } content: {
            HeadingGroup(
                "Hello, world.",
                level: 1,
                subtitle: "Compiled to valid HTML5, AemiCSS, sitemap.xml, robots.txt, llms.txt, and a Markdown twin."
            )
            LabeledList(style: .horizontal) {
                LabeledContent("HTML", value: "SwiftUI-aligned DSL (Table, DisclosureGroup, ScrollView, Picker)")
                LabeledContent("CSS", value: "AemiCSS with automatic dead-rule pruning")
                LabeledContent("JavaScript", value: "0 B static default (strict CSP)")
            }
            DisclosureGroup("What is generated on build?") {
                p("index.html, index.md, sitemap.xml, robots.txt, and llms.txt — audited automatically.")
            }
        }
    }
}
```

## SwiftUI-Aligned Structural HTML5 DSL

You can always write raw HTML5 tags (`table`, `thead`, `details`, `dl`, `select`), or reach for Esperluette's SwiftUI-aligned structural components that enforce valid HTML5 nesting, accessibility landmarks, and responsive overflow automatically:

| Component | HTML5 Output | Built-In Superpowers |
| --- | --- | --- |
| `Table` / `TableRow` / `TableCell` / `TableHeaderCell` | `<table>`, `<caption>`, `<colgroup>`, `<thead>`/`<tbody>`/`<tfoot>` | Accessible `.scroll`, `.fit`, `.bleed`, or zero-JS `.switchable(id:)` (Scroll / Wide / Fit), typed `colSpan`/`rowSpan`/`scope`/`alignment` |
| `DisclosureGroup` | `<details>` + `<summary>` | Guarantees `<summary>` first; native HTML5 exclusive accordion via `group:` |
| `ScrollView` | `<div class="es-scroll-*" tabindex="0" role="region">` | Keyboard-scrollable horizontal/vertical overflow guard for wide diagrams or code |
| `LabeledList` / `LabeledContent` | `<dl>` + `<div><dt><dd></div>` | Responsive horizontal or stacked key/value metadata lists |
| `GroupBox` / `Picker` / `ProgressView` / `Gauge` | `<fieldset>`/`<legend>`, `<select>`/`<optgroup>`, `<progress>`, `<meter>` | Automatic `<label for="...">`, `selected` matching, and range attributes |
| `Figure` / `HeadingGroup` / `RubyAnnotation` | `<figure>`/`<figcaption>`, `<hgroup>`, `<ruby>`/`<rp>`/`<rt>` | Clean editorial captions, subtitles, and ruby glosses |

Explore live rendered code + preview specimens for every component on the [Components & Markup Showcase](/markup-showcase).

## Macros & Result Builders

Esperluette uses concise Swift attributes to eliminate repetitive boilerplate while keeping types explicit:

| Attribute | Purpose |
| --- | --- |
| `@Page` | Declares a validated clean route, nested child (`parent:`), dynamic child, or HTTP error page (`error: .notFound`) |
| `@Routes` | Root route builder on `Site.routes` enforcing `Parent == NoParent` |
| `@Subroutes` | Child route builder inside `.children { ... }` enforcing `Child.Parent == Parent` |
| `@Stores` / `@Store` | Registers concurrent `SiteStore` providers on `Site.stores` and reads them with zero prop drilling |
| `@Artifacts` | Registers post-build static copies, OpenGraph PNGs, RSS/Atom feeds, PDFs, and custom exports |
| `@Tokens` / `@CSSTokens` | Synthesizes compile-time checked `CSSClass` tokens |
| `@Component` / `@Style` | Scopes view CSS classes and auto-collects co-located `StyleSheet` rules |
| `@Entry` / `@Environment` | Declares and reads typed `EnvironmentValues` entries |

## Zero-Recompile Dev Loop

Compiling Swift takes a second or two, whereas re-rendering Markdown or JSON takes milliseconds. `esperluette dev` separates watched paths into two buckets so content edits refresh almost instantaneously:

| Change Category | Watched Paths | Action |
| --- | --- | --- |
| Swift & Catalogs | `Sources/`, `Plugins/`, `Package.swift`, `*.xcstrings` | Recompiles debug binary via `swift build` |
| Content & Data | `content/`, `_posts/`, `_data/`, `assets/`, custom `SiteStore` paths | Invokes the already-compiled binary directly |

> **How custom folders stay fast:** Registered `SiteStore` providers publish their `watchedPaths` into `.esperluette/watch-paths.json`, so editing a custom data directory triggers an instant re-render without recompiling Swift.

## Production Build & Built-In Audit

```bash
swift build -c release
.build/release/Site build --output dist
```

Every build automatically runs `SiteAuditor` against the generated `dist/` directory — checking WHATWG HTML5 conformance, W3C CSS validity, WCAG 2.1 contrast and accessibility labels, and every internal link target — while emitting deterministic `_headers`, `_redirects`, `sitemap.xml`, `robots.txt`, and `llms.txt`. Browse six progressive runnable examples in [`Examples/`](https://github.com/g-cqd/Esperluette/tree/main/Examples).
