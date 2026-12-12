+++
title = "Data Providers & Site Stores"
summary = "Loading Markdown, JSON, YAML, TOML, and remote HTTP APIs concurrently with caching and @Store injection."
order = 3
category = "Data"
+++
Real sites rarely hard-code every paragraph inside Swift files. Articles live in Markdown folders, project metadata lives in JSON or YAML, and release notes or repository stats may come from a remote HTTP API.

Reading those files independently inside every page would be slow, repetitive, and fragile (especially if an external API is temporarily unreachable). Esperluette solves this with two abstractions:

1. **`DataProvider<Value>`** — describes *where* data comes from and how to decode, filter, sort, cache, or fall back when offline.
2. **`SiteStore`** — registers a `DataProvider` once on `Site.stores`, loads all registered stores **concurrently** at the start of a build, and makes their values readable synchronously from any `Page` or `View` via `@Store`.

## Built-In Primitives

| Provider | Source | Built-In Decoders |
| --- | --- | --- |
| `FileProvider` | Repo file or `SiteDirectory` | `.json`, `.dataJSON`, `.yaml`, `.toml`, `.text`, `.bytes` |
| `BundleResourceProvider` | SwiftPM `Bundle.module` | `.json`, `.text` |
| `DirectoryProvider` | Flat or recursive folder | Custom `(fileName, relativePath, Data)` parser |
| `MarkdownDirectoryProvider` | `.md` folder | YAML (`---`), TOML (`+++`), JSON front matter via `AemiFrontMatter` |
| `LocalizedMarkdownDirectoryProvider` | `content/en/`, `content/fr/` | Pairs translated documents sharing the same slug |
| `HTTPProvider` | Remote HTTP (`AemiHTTP`) | `.json`, `.text`, `.bytes` with `.cachedWithETag` |

## Defining a Markdown Store

First declare a `Decodable & Sendable` front-matter struct matching the metadata header at the top of each `.md` file (YAML `---` or TOML `+++` — notice this guide itself uses TOML `+++`!):

```swift
struct GuideFrontMatter: Decodable, Sendable, Hashable {
    let title: String
    let summary: String
    let order: Int
    let category: String
}

struct GuidesStore: SiteStore {
    static var provider: some DataProvider<[MarkdownDocument<GuideFrontMatter>]> {
        MarkdownDirectoryProvider<GuideFrontMatter>(directory: .custom("content/guides"))
            .sorted { $0.frontMatter.order < $1.frontMatter.order }
    }

    static var defaultValue: [MarkdownDocument<GuideFrontMatter>] { [] }
}
```

## Composing Resilient Remote Stores

Network requests should never break a local build when you are on a plane or hit an API rate limit. Chain `.cachedWithETag(ttlSeconds:)` and `.fallback(to:)` to combine live HTTP data with a checked-in JSON snapshot:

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

> **How HTTP conditional caching works:** After `ttlSeconds` elapses, `CachedHTTPProvider` sends `If-None-Match` and `If-Modified-Since` headers. If the server replies `304 Not Modified`, the cached payload is reused with minimal bandwidth; if the machine is offline, it falls back cleanly to the stale cache or local snapshot.

## Concurrent Preloading & `@Store`

Register every store once on `Site.stores`, then read them anywhere in your view hierarchy without threading arguments through intermediate layout views:

```swift
@Stores
var stores: [SiteStoreRegistration] {
    GuidesStore.self
    GitHubReposStore.self
}

@Page("/guides")
struct GuidesIndexPage: Page {
    @Store(GuidesStore.self) private var guides

    var body: some View {
        ul {
            for doc in guides {
                li {
                    SiteLink(to: GuideRoute(slug: doc.slug)) { doc.frontMatter.title }
                }
            }
        }
    }
}
```

### Sharing Stores Across Build Artifacts

Inside `configureBuild(_:in:)` and `artifacts(in:)`, read the exact same preloaded data with `context.store(MyStore.self)` so RSS/Atom feeds, `llms.txt` summaries, JSON endpoints, and OpenGraph cards never re-read disk or make duplicate network calls. Built on [AemiJSON](https://github.com/g-cqd/AemiJSON) and [AemiHTTP](https://github.com/g-cqd/AemiHTTP).
