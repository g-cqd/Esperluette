import Esperluette
import Foundation
import Synchronization
import Testing

@testable import EsperluettePublish

private struct RichFrontMatter: Decodable, Sendable, Hashable {
    struct Author: Decodable, Sendable, Hashable {
        let name: String
    }

    let title: String
    let tags: [String]?
    let author: Author?
}

private struct ConfigFixture: Codable, Sendable, Hashable {
    let name: String
    let version: Int
}

@Page("/og-check")
private struct RelativeOGPage: Page {
    @Environment(\.route) private var route
    var metadata: PageMetadata {
        PageMetadata(
            title: "OG Check",
            description: "Checks root-relative og:image resolution.",
            openGraphImage: "/assets/og/check.png"
        )
    }
    var body: some View { main { h1(route.canonicalURL) } }
}

@Suite("Esperluette 0.7.0 · AemiFrontMatter (YAML/TOML/JSON), Localized MD, ETag Cache & Dev Watch Manifest")
struct V070ProvidersAndDevWatchTests {
    @Test("MarkdownDirectoryProvider decodes YAML, TOML, and JSON front matter via AemiFrontMatter")
    func multiFormatFrontMatterAndFileProviders() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v070-fm-\(UUID().uuidString)")
        let postsDir = root.appendingPathComponent("_posts")
        let dataDir = root.appendingPathComponent("_data")
        try fm.createDirectory(at: postsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try """
        ---
        title: "YAML Post"
        tags:
          - swift
          - yaml
        author:
          name: "Ada"
        ---
        YAML body.
        """
        .write(to: postsDir.appendingPathComponent("2026-04-03-yaml-post.md"), atomically: true, encoding: .utf8)

        try """
        +++
        title = "TOML Post"
        tags = ["swift", "toml"]

        [author]
        name = "Grace"
        +++
        TOML body.
        """
        .write(to: postsDir.appendingPathComponent("2026-04-02-toml-post.md"), atomically: true, encoding: .utf8)

        try """
        {"title": "JSON Post", "tags": ["json"], "author": {"name": "Alan"}}
        JSON body.
        """
        .write(to: postsDir.appendingPathComponent("2026-04-01-json-post.md"), atomically: true, encoding: .utf8)

        try "name: esperluette\nversion: 7\n"
            .write(
                to: dataDir.appendingPathComponent("config.yaml"),
                atomically: true,
                encoding: .utf8
            )
        try "name = \"esperluette\"\nversion = 7\n"
            .write(
                to: dataDir.appendingPathComponent("config.toml"),
                atomically: true,
                encoding: .utf8
            )

        let ctx = ProviderContext(rootDirectory: root.path)
        let docs = try await MarkdownDirectoryProvider<RichFrontMatter>(directory: .posts).load(in: ctx)
        #expect(docs.count == 3)
        #expect(docs.map(\.frontMatter.title) == ["YAML Post", "TOML Post", "JSON Post"])
        #expect(docs[0].frontMatter.author?.name == "Ada")
        #expect(docs[1].frontMatter.author?.name == "Grace")
        #expect(docs[2].frontMatter.author?.name == "Alan")
        #expect(docs[0].bodyMarkdown == "YAML body.")
        #expect(docs[1].bodyMarkdown == "TOML body.")
        #expect(docs[2].bodyMarkdown == "JSON body.")

        let yamlCfg = try await FileProvider<ConfigFixture>.yaml("config.yaml", in: .data).load(in: ctx)
        let tomlCfg = try await FileProvider<ConfigFixture>.toml("config.toml", in: .data).load(in: ctx)
        #expect(yamlCfg == ConfigFixture(name: "esperluette", version: 7))
        #expect(tomlCfg == ConfigFixture(name: "esperluette", version: 7))
    }

    @Test("LocalizedMarkdownDirectoryProvider pairs EN/FR slugs and reports watched locale paths")
    func localizedMarkdownDirectoryProvider() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v070-loc-\(UUID().uuidString)")
        let enDir = root.appendingPathComponent("content/en")
        let frDir = root.appendingPathComponent("content/fr")
        try fm.createDirectory(at: enDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: frDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try "---\ntitle: \"Guide\"\n---\nEnglish guide."
            .write(
                to: enDir.appendingPathComponent("guide.md"),
                atomically: true,
                encoding: .utf8
            )
        try "---\ntitle: \"Guide FR\"\n---\nGuide français."
            .write(
                to: frDir.appendingPathComponent("guide.md"),
                atomically: true,
                encoding: .utf8
            )
        try "---\ntitle: \"English Only\"\n---\nOnly EN."
            .write(
                to: enDir.appendingPathComponent("notes.md"),
                atomically: true,
                encoding: .utf8
            )

        let provider = LocalizedMarkdownDirectoryProvider<RichFrontMatter>(
            rootDirectory: .content,
            locales: [.english, .french]
        )
        #expect(provider.watchedPaths == ["content/en", "content/fr"])

        let docs = try await provider.load(in: ProviderContext(rootDirectory: root.path))
        #expect(docs.count == 3)
        let enGuide = docs.first { $0.locale == .english && $0.slug == "guide" }
        let enNotes = docs.first { $0.locale == .english && $0.slug == "notes" }
        #expect(enGuide?.availableLocales == [.english, .french])
        #expect(enNotes?.availableLocales == [.english])
    }

    @Test("CachedHTTPProvider sends If-None-Match and reuses cached value on 304 Not Modified")
    func conditionalETagRevalidation() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v070-etag-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let seenHeaders = Mutex<[[String: String]]>([])
        let mode = Mutex<String>("initial")

        let ctx = ProviderContext(
            rootDirectory: root.path,
            cacheDirectory: root.appendingPathComponent("cache").path,
            fetchHTTP: { _, headers in
                seenHeaders.withLock { $0.append(headers) }
                let phase = mode.withLock { $0 }
                if phase == "initial" {
                    return HTTPProviderResponse(
                        statusCode: 200,
                        headers: ["etag": "\"v1\"", "last-modified": "Mon, 01 Jan 2026 00:00:00 GMT"],
                        body: Array("{\"name\":\"alpha\",\"version\":1}".utf8)
                    )
                }
                if headers["If-None-Match"] == "\"v1\"" && phase == "not-modified" {
                    return HTTPProviderResponse(statusCode: 304, headers: ["etag": "\"v1\""], body: [])
                }
                return HTTPProviderResponse(
                    statusCode: 200,
                    headers: ["etag": "\"v2\""],
                    body: Array("{\"name\":\"alpha\",\"version\":2}".utf8)
                )
            }
        )

        let base = HTTPProvider<ConfigFixture>.json("https://api.example.test/cfg")

        // 1. Initial 200 populates cache + ETag.
        let v1 = try await base.cachedWithETag(ttlSeconds: 0).load(in: ctx)
        #expect(v1 == ConfigFixture(name: "alpha", version: 1))

        // 2. Expired TTL sends If-None-Match: "v1" -> 304 Not Modified reuses cached v1.
        mode.withLock { $0 = "not-modified" }
        let revalidated = try await base.cachedWithETag(ttlSeconds: 0).load(in: ctx)
        #expect(revalidated == v1)
        let secondHeaders = seenHeaders.withLock { $0[1] }
        #expect(secondHeaders["If-None-Match"] == "\"v1\"")
        #expect(secondHeaders["If-Modified-Since"] == "Mon, 01 Jan 2026 00:00:00 GMT")

        // 3. Server changes ETag to "v2" -> 200 updates cache to v2.
        mode.withLock { $0 = "updated" }
        let v2 = try await base.cachedWithETag(ttlSeconds: 0).load(in: ctx)
        #expect(v2 == ConfigFixture(name: "alpha", version: 2))
    }

    @Test("DevWatchClassifier persists and merges custom SiteStore watchedPaths manifest")
    func devWatchManifestMerging() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v070-watch-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        DevWatchClassifier.writeStoreWatchedPaths(
            ["notes", "config/nav.toml", "content", "notes"],
            rootDirectory: root.path
        )
        let resolved = DevWatchClassifier.resolvedWatchedPaths(rootDirectory: root.path)
        #expect(resolved.contains("notes"))
        #expect(resolved.contains("config/nav.toml"))
        #expect(resolved.contains("Sources"))
        #expect(resolved.filter { $0 == "content" }.count == 1)
    }

    @Test("PageRenderer resolves root-relative openGraphImage and SiteCLIRunner discovers staged static/custom paths")
    func relativeOpenGraphAndDiscoveredArtifactPaths() throws {
        let scope = RenderScope(
            route: RouteContext(
                siteHost: "example.test",
                siteBaseURL: "https://example.test",
                path: "/og-check"
            )
        )
        let rendered = PageRenderer.render(RelativeOGPage(), scope: scope)
        #expect(rendered.html.contains("content=\"https://example.test/assets/og/check.png\""))
        #expect(rendered.html.contains("<h1>https://example.test/og-check</h1>"))

        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v071-disc-\(UUID().uuidString)")
        let imgDir = root.appendingPathComponent("assets/images/attached")
        try fm.createDirectory(at: imgDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data("png".utf8).write(to: imgDir.appendingPathComponent("shot.png"))

        let discovered = SiteCLIRunner.discoveredArtifactPaths(
            from: [
                .mergeDirectory(source: "assets", destination: "assets"),
                SiteArtifact.customOutput(paths: ["/api/projects.json"], { _ in })
            ],
            rootDirectory: root.path
        )
        #expect(discovered.contains("/assets/images/attached/shot.png"))
        #expect(discovered.contains("/api/projects.json"))
    }

    @Test("HostingTarget.githubPages mounts subpath href/src, emits .nojekyll and HTML redirect stubs")
    func githubPagesSubpathHosting() throws {
        #expect(RoutePath.mountPrefix(fromBaseURL: "https://g-cqd.github.io/Esperluette") == "/Esperluette")
        #expect(RoutePath.mountPrefix(fromBaseURL: "https://aemi.studio") == "")
        #expect(RoutePath.mount("/guides", prefix: "/Esperluette") == "/Esperluette/guides")
        #expect(RoutePath.mount("/", prefix: "/Esperluette") == "/Esperluette/")

        let fm = FileManager.default
        let outDir = fm.temporaryDirectory.appendingPathComponent("esperluette-ghpages-\(UUID().uuidString)")
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outDir) }

        var cfg = SiteConfiguration(
            title: "Docs",
            summary: "GitHub Pages subpath test.",
            host: "g-cqd.github.io",
            baseURL: "https://g-cqd.github.io/Esperluette",
            locales: [.english, .french],
            styleSheet: ThemeStyleSheet.base
        )
        cfg.hosting = .githubPages

        let ctx = SiteBuildContext(rootDirectory: outDir.path, outputDirectory: outDir.path, configuration: cfg)
        let pages = SiteBuildContext.$current.withValue(ctx) { ctx.page(RelativeOGPage()) }
        let report = try SiteBuilder.build(
            pages: pages,
            config: SiteBuildConfig(
                configuration: cfg,
                redirects: [RedirectRule(from: "/docs", to: "/og-check", status: 301)]
            ),
            outputDirectory: outDir.path
        )
        #expect(report.auditFindings.isEmpty)
        #expect(fm.fileExists(atPath: outDir.appendingPathComponent(".nojekyll").path))
        #expect(!fm.fileExists(atPath: outDir.appendingPathComponent("_headers").path))

        let html = try String(contentsOf: outDir.appendingPathComponent("og-check/index.html"), encoding: .utf8)
        #expect(html.contains("href=\"/Esperluette/og-check.md\""))
        #expect(html.contains("url(\"/Esperluette/assets/fonts/"))
        #expect(html.contains("\"href_matches\":\"/Esperluette/*\""))

        let redirectStub = try String(contentsOf: outDir.appendingPathComponent("docs/index.html"), encoding: .utf8)
        #expect(redirectStub.contains("url=/Esperluette/og-check"))
        #expect(redirectStub.contains("https://g-cqd.github.io/Esperluette/og-check"))
    }

    @Test("MarkdownHTMLRenderer emits unique heading IDs, extracts TOC headings, and highlights rich Swift tokens")
    func markdownHeadingsAndRichHighlighting() {
        let md = """
            ## Getting Started

            Use `@Page` with `DataProvider`.

            ### Zero-Recompile Loop

            ```swift
            // Build-time store
            @Page("/about")
            struct AboutPage: Page {
                let count = 42
                func render() -> String { "ok" }
            }
            ```

            ## Getting Started
            """
        let rendered = MarkdownHTMLRenderer.render(md)
        #expect(rendered.headings.count == 3)
        #expect(rendered.headings[0] == MarkdownHeading(level: 2, title: "Getting Started", id: "getting-started"))
        #expect(
            rendered.headings[1] == MarkdownHeading(level: 3, title: "Zero-Recompile Loop", id: "zero-recompile-loop")
        )
        #expect(rendered.headings[2] == MarkdownHeading(level: 2, title: "Getting Started", id: "getting-started-2"))
        #expect(rendered.html.contains("<h2 id=\"getting-started\">Getting Started</h2>"))
        #expect(rendered.html.contains("<h3 id=\"zero-recompile-loop\">Zero-Recompile Loop</h3>"))
        #expect(rendered.html.contains("<h2 id=\"getting-started-2\">Getting Started</h2>"))
        #expect(rendered.html.contains("class=\"tok-kw\""))
        #expect(rendered.html.contains("class=\"tok-type\""))
        #expect(rendered.html.contains("class=\"tok-attr\""))
        #expect(rendered.html.contains("class=\"tok-string\""))
        #expect(rendered.html.contains("class=\"tok-num\""))
        #expect(rendered.html.contains("class=\"tok-comment\""))
    }
}
