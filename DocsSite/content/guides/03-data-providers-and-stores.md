+++
title = "Data Providers & Site Stores"
summary = "Protocol-first filesystem and remote HTTP stores with AemiFrontMatter, AemiJSON, and @Store."
order = 3
category = "Data"
+++
`DataProvider<Value>` unifies local files, predefined site directories (`SiteDirectory`), bundled SwiftPM resources, and remote HTTP APIs (`AemiHTTP`) behind one composable, `Sendable` protocol.

## Built-In Primitives

- `FileProvider.json(_:in:)`, `.dataJSON(_:)`, `.yaml(_:in:)`, `.toml(_:in:)`, `.text`, `.bytes`
- `BundleResourceProvider.json(_:in:)`
- `DirectoryProvider` (flat or recursive)
- `MarkdownDirectoryProvider<FrontMatter>` (YAML `---`, TOML `+++`, or JSON front matter via `AemiFrontMatter`)
- `LocalizedMarkdownDirectoryProvider<FrontMatter>` (`content/en/`, `content/fr/` slug pairing)
- `HTTPProvider.json(_:)` with `.cachedWithETag(ttlSeconds:)` (`304 Not Modified`) and `.fallback(to:)`

## Concurrent Preloading & `@Store`

```swift
struct GuidesStore: SiteStore {
    static var provider: some DataProvider<[MarkdownDocument<GuideFrontMatter>]> {
        MarkdownDirectoryProvider<GuideFrontMatter>(directory: .custom("content/guides"))
            .sorted { $0.frontMatter.order < $1.frontMatter.order }
    }
    static var defaultValue: [MarkdownDocument<GuideFrontMatter>] { [] }
}
```

Declare stores once on `Site.stores` (`@SiteStoreBuilder`), read them anywhere with `@Store(GuidesStore.self)` (zero prop drilling), and consume them in `configureBuild(_:in:)` or `artifacts(in:)` via `context.store(GuidesStore.self)`.
