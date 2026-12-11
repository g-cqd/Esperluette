+++
title = "Data Providers & Site Stores"
summary = "Protocol-first filesystem and remote HTTP stores with AemiFrontMatter, AemiJSON, and @Store."
order = 3
category = "Data"
+++
`DataProvider<Value>` unifies local files, predefined site directories (`SiteDirectory`), bundled SwiftPM resources, and remote HTTP APIs (`AemiHTTP`) behind one composable, `Sendable` protocol.

## Built-In Primitives

| Provider | Source | Built-In Decoders |
| --- | --- | --- |
| `FileProvider` | Repo file or `SiteDirectory` | `.json`, `.dataJSON`, `.yaml`, `.toml`, `.text`, `.bytes` |
| `BundleResourceProvider` | SwiftPM `Bundle.module` | `.json`, `.text` |
| `DirectoryProvider` | Flat or recursive folder | Custom `(fileName, relativePath, Data)` parser |
| `MarkdownDirectoryProvider` | `.md` folder | YAML (`---`), TOML (`+++`), JSON via `AemiFrontMatter` |
| `LocalizedMarkdownDirectoryProvider` | `content/en/`, `content/fr/` | Pairs translated documents sharing the same slug |
| `HTTPProvider` | Remote HTTP (`AemiHTTP`) | `.json`, `.text`, `.bytes` with `.cachedWithETag` |

## Composing Resilient Stores

Chain `.cachedWithETag(ttlSeconds:)`, `.fallback(to:)`, `.filter`, `.map`, and `.sorted` to combine live remote data with deterministic checked-in snapshots:

```swift
struct GitHubReposStore: SiteStore {
    static var provider: some DataProvider<[String: GitHubRepo]> {
        HTTPProvider<[String: GitHubRepo]>
            .json("https://api.github.com/users/g-cqd/repos")
            .cachedWithETag(ttlSeconds: 21_600)
            .fallback(to: FileProvider.dataJSON("github.json"))
    }

    static var defaultValue: [String: GitHubRepo] { [:] }
}
```

> **304 Not Modified:** After `ttlSeconds` elapses, `CachedHTTPProvider` sends `If-None-Match` and `If-Modified-Since`, reuses the cached payload on `304`, and falls back to stale cache if offline.

## Concurrent Preloading & `@Store`

Register stores once on `Site.stores`, and read them synchronously anywhere with zero prop drilling:

```swift
@SiteStoreBuilder
var stores: [SiteStoreRegistration] {
    GuidesStore.self
    GitHubReposStore.self
}

@Page("/guides")
struct GuidesIndexPage: Page {
    @Store(GuidesStore.self) private var guides
    ...
}
```

### Consuming Stores in Build Config & Artifacts

Use `configureBuild(_:in:)` and `artifacts(in:)` via `context.store(MyStore.self)` so `llms.txt` sections, JSON APIs, and OpenGraph cards reuse the exact same preloaded store values without re-reading disk. Built on [AemiJSON](https://github.com/g-cqd/AemiJSON) and [AemiHTTP](https://github.com/g-cqd/AemiHTTP).
