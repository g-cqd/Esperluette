# Esperluette

A Swift 6, SwiftUI-like static site generator built on the [Aemi](https://github.com/g-cqd/Aemi) package family.

## Highlights

- **Human-friendly SwiftUI-like DSL:** `var body: some View` for pure composition, `ScopedView` / `ScopeReader` for explicit zero-global `RenderScope` access, and `StyledComponent` / `ComponentStyle` for natively extending or superseding components in consuming sites.
- **Tight CSS factoring:** typed `@layer` CSS DSL with a two-pass DOM linker that tree-shakes unused rules and tokens, deduplicates declarations, minifies natively, and compacts class names in `--release` builds.
- **SIMD-accelerated rendering:** built directly on `AemiKernels` (`copyUntilControlOrAny`, byte-set scans, ASCII folding, Base64), `AemiDigest`, `AemiHTML`, `AemiMarkdown`, `AemiLexers`, `AemiJSON`, `AemiURL`, and `AemiHTTP`.
- **Built-in performance, SEO & agent readiness:** default-on font thinning, AVIF/WebP image optimization, on-demand cached SF Symbols SVGs, Xcode 26 `.xcstrings` String Catalog localization, Speculation Rules, Cloudflare `_headers`/`_redirects`, sectioned `sitemap.xml`, `llms.txt`, and Markdown page twins.

## Development

```sh
ESPERLUETTE_DEV=1 ESPERLUETTE_LOCAL_DEPS=1 swift test --disable-xctest
swiftlint --strict Sources
deadwood Sources && arcleak Sources && dolly analyze Sources
```
