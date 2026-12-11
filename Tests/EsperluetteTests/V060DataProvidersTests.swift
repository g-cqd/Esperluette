import Esperluette
import Foundation
import Synchronization
import Testing

private struct TestPostFM: Decodable, Sendable, Hashable {
    let title: String
    let tags: [String]?
    let featured: Bool?
    let rank: Int?
}

private struct TestPostRoute: SiteRoute {
    let slug: String
    var routePath: String { "/posts/\(slug)" }
    var isLocalized: Bool { false }
}

private struct TestRemoteItem: Codable, Sendable, Hashable {
    let id: String
    let label: String
}

private struct TestPostsStore: SiteStore {
    static var provider: some DataProvider<[MarkdownDocument<TestPostFM>]> {
        MarkdownDirectoryProvider<TestPostFM>(directory: .posts)
    }

    static var defaultValue: [MarkdownDocument<TestPostFM>] { [] }
}

private struct TestCatalogStore: SiteStore {
    static var provider: some DataProvider<[TestRemoteItem]> {
        HTTPProvider<[TestRemoteItem]>.json("https://api.example.test/items")
            .cached(ttlSeconds: 3600)
            .fallback(to: FileProvider<[TestRemoteItem]>.dataJSON("items.json"))
    }

    static var defaultValue: [TestRemoteItem] { [] }
}

@Page("/")
private struct StoreHomePage: Page {
    @Store(TestCatalogStore.self) private var items
    @Store(TestPostsStore.self) private var posts

    var metadata: PageMetadata {
        PageMetadata(title: "Home (\(items.count))", description: "Store-driven home.")
    }

    var body: some View {
        SiteShell {
            SiteBrandLink(mode: .chevronBack) { "StoreSite" }
        } content: {
            h1("Items: \(items.map(\.label).joined(separator: ", "))")
            p("Posts: \(posts.count)")
        }
    }
}

@Page("/blog", localized: false, section: .archive)
private struct StoreBlogIndexPage: Page {
    @Store(TestPostsStore.self) private var posts

    var metadata: PageMetadata {
        PageMetadata(title: "Blog", description: "Blog index.")
    }

    var body: some View {
        SiteShell {
            SiteBrandLink(mode: .chevronBack) { "StoreSite" }
        } content: {
            h1("Blog (\(posts.count))")
        }
    }
}

@Page(parent: StoreBlogIndexPage.self, section: .archive)
private struct StorePostPage: DynamicPage {
    let document: MarkdownDocument<TestPostFM>

    var route: TestPostRoute { TestPostRoute(slug: document.slug) }
    var lastModified: String? { document.date }

    var metadata: PageMetadata {
        PageMetadata(title: document.frontMatter.title, description: "Post \(document.slug)")
    }

    var body: some View {
        SiteShell {
            SiteBrandLink(mode: .chevronBack) { "StoreSite" }
        } content: {
            h1(document.frontMatter.title)
            p(document.bodyMarkdown)
        }
    }
}

@Page(error: .notFound)
private struct Playground404Page: Page {
    private static let items: [NotFoundRouteItem] = [
        .page(StoreHomePage.self),
        .page(StoreBlogIndexPage.self)
    ]

    var metadata: PageMetadata {
        PageMetadata(
            title: "404 · StoreSite",
            description: "Page not found.",
            scripts: [NotFoundPlayground.script(host: "stores.example", routes: Self.items)]
        )
    }

    var body: some View {
        SiteShell {
            SiteBrandLink(mode: .chevronBack) { "StoreSite" }
        } content: {
            h1("404")
            p("Page not found.")
            NotFoundPlayground(host: "stores.example", routes: Self.items)
        }
    }
}

@Page("/twin")
private struct HiddenTwinCheckPage: Page {
    var metadata: PageMetadata { PageMetadata(title: "Twin", description: "Checks hidden twin suppression.") }
    var body: some View {
        main {
            p("Shown")
            div(.hidden()) { "SecretHidden" }
            div(.custom("hidden", "false")) { "ExplicitVisible" }
        }
    }
}

private final class CountingProvider: DataProvider {
    let counter: Mutex<Int>
    let failOnCall: Mutex<Bool>
    let payload: TestRemoteItem

    init(payload: TestRemoteItem) {
        self.counter = Mutex(0)
        self.failOnCall = Mutex(false)
        self.payload = payload
    }

    var cacheKey: String { "counting:\(payload.id)" }

    func load(in _: ProviderContext) async throws -> TestRemoteItem {
        counter.withLock { $0 += 1 }
        if failOnCall.withLock({ $0 }) {
            throw ProviderError.httpStatus(url: "https://counting.test", statusCode: 503)
        }
        return payload
    }
}

@Suite("Esperluette 0.6.0 · DataProvider Protocol, Remote/FS Stores, @Store, .children & Pages(from:)")
struct V060DataProvidersTests {
    @Test("End-to-end: MarkdownDirectoryProvider + HTTPProvider fallback + @Store + .children + Pages(from:)")
    func endToEndStoresAndTypedSubtrees() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v060-e2e-\(UUID().uuidString)")
        let postsDir = root.appendingPathComponent("_posts")
        let dataDir = root.appendingPathComponent("_data")
        let outDir = root.appendingPathComponent("dist")
        try fm.createDirectory(at: postsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try """
        ---
        title: "First Post"
        tags: [swift, static]
        featured: true
        rank: 1
        ---
        Hello from markdown body.
        """
        .write(to: postsDir.appendingPathComponent("2026-04-10-first.md"), atomically: true, encoding: .utf8)

        try """
        ---
        title: "Draft Post"
        draft: true
        ---
        Hidden draft.
        """
        .write(to: postsDir.appendingPathComponent("2026-04-12-draft.md"), atomically: true, encoding: .utf8)

        try """
        [{"id":"a","label":"FallbackAlpha"},{"id":"b","label":"FallbackBeta"}]
        """
        .write(to: dataDir.appendingPathComponent("items.json"), atomically: true, encoding: .utf8)

        // Simulate offline HTTP failure -> falls back cleanly to _data/items.json!
        let providerCtx = ProviderContext(
            rootDirectory: root.path,
            cacheDirectory: root.appendingPathComponent(".esperluette/cache").path,
            includeDrafts: false,
            fetchHTTP: { url, _ in
                HTTPProviderResponse(statusCode: 503, body: Array("offline \(url)".utf8))
            }
        )

        @SiteStoreBuilder
        var registrations: [SiteStoreRegistration] {
            TestPostsStore.self
            TestCatalogStore.self
        }

        let watched = Set(registrations.flatMap(\.watchedPaths))
        #expect(watched.contains("_posts"))
        #expect(watched.contains("_data/items.json"))

        let registry = try await SiteStoreLoader.load(registrations, in: providerCtx)
        let loadedPosts = registry.value(for: TestPostsStore.self)
        #expect(loadedPosts.count == 1)
        #expect(loadedPosts[0].slug == "first")
        #expect(loadedPosts[0].date == "2026-04-10")
        #expect(loadedPosts[0].frontMatter.tags == ["swift", "static"])
        #expect(loadedPosts[0].frontMatter.featured == true)
        #expect(loadedPosts[0].frontMatter.rank == 1)

        let cfg = SiteConfiguration(
            title: "StoreSite",
            summary: "Verifies DataProvider + @Store + .children + Pages.",
            host: "stores.example",
            locales: [.english],
            styleSheet: ThemeStyleSheet.base
        )
        let buildCtx = SiteBuildContext(
            rootDirectory: root.path,
            outputDirectory: outDir.path,
            configuration: cfg,
            stores: registry
        )

        @SiteRouteBuilder
        func buildRoutes() -> [SitePageEntry] {
            StoreHomePage()
            StoreBlogIndexPage()
                .children {
                    Pages(from: TestPostsStore.self) { doc in
                        StorePostPage(document: doc)
                    }
                }
        }

        let pages = SiteBuildContext.$current.withValue(buildCtx) { buildRoutes() }
        var env = EnvironmentValues()
        env.stores = registry
        let report = try SiteBuilder.build(
            pages: pages,
            config: SiteBuildConfig(configuration: cfg, environment: env, emitSpeculationRules: false),
            outputDirectory: outDir.path
        )
        #expect(report.auditFindings.isEmpty)

        let homeHTML = try String(contentsOf: outDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(homeHTML.contains("<title>Home (2)</title>"))
        #expect(homeHTML.contains("FallbackAlpha, FallbackBeta"))
        #expect(homeHTML.contains("Posts: 1"))

        let postHTML = try String(contentsOf: outDir.appendingPathComponent("posts/first/index.html"), encoding: .utf8)
        #expect(postHTML.contains("First Post"))
        #expect(postHTML.contains("href=\"/blog\""))
    }

    @Test("CachedDataProvider honors TTL hits, refreshes after expiry, and falls back to stale cache on error")
    func cachedProviderLifecycle() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v060-cache-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let ctx = ProviderContext(
            rootDirectory: root.path,
            cacheDirectory: root.appendingPathComponent("cache").path
        )

        let upstream = CountingProvider(payload: TestRemoteItem(id: "x1", label: "Live"))

        // 1. Fresh load populates cache.
        let cached = upstream.cached(ttlSeconds: 3600, allowStaleOnError: true)
        let first = try await cached.load(in: ctx)
        #expect(first.label == "Live")
        #expect(upstream.counter.withLock { $0 } == 1)

        // 2. Second load hits disk cache -> upstream NOT called again.
        let second = try await cached.load(in: ctx)
        #expect(second == first)
        #expect(upstream.counter.withLock { $0 } == 1)

        // 3. Zero TTL with failing upstream -> returns stale cache seamlessly!
        upstream.failOnCall.withLock { $0 = true }
        let staleAllowed = upstream.cached(ttlSeconds: 0, allowStaleOnError: true)
        let third = try await staleAllowed.load(in: ctx)
        #expect(third == first)
        #expect(upstream.counter.withLock { $0 } == 2)

        // 4. Stale disallowed -> propagates upstream error.
        let strict = upstream.cached(ttlSeconds: 0, allowStaleOnError: false)
        await #expect(throws: ProviderError.self) {
            _ = try await strict.load(in: ctx)
        }
    }

    @Test("HTTPProvider, FileProvider, DirectoryProvider & composable map/filter/sorted modifiers")
    func providerPrimitivesAndModifiers() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v060-prim-\(UUID().uuidString)")
        let notesDir = root.appendingPathComponent("content/notes")
        try fm.createDirectory(at: notesDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try "beta".write(to: notesDir.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        try "alpha".write(to: notesDir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)

        let ctx = ProviderContext(
            rootDirectory: root.path,
            fetchHTTP: { url, _ in
                if url.hasSuffix("/ok.json") {
                    return HTTPProviderResponse(
                        statusCode: 200,
                        body: Array("[{\"id\":\"2\",\"label\":\"Z\"},{\"id\":\"1\",\"label\":\"A\"}]".utf8)
                    )
                }
                return HTTPProviderResponse(statusCode: 404, body: [])
            }
        )

        let remoteSorted = HTTPProvider<[TestRemoteItem]>.json("https://example.test/ok.json")
            .filter { $0.id == "1" || $0.id == "2" }
            .sorted { $0.label < $1.label }
        let items = try await remoteSorted.load(in: ctx)
        #expect(items.map(\.label) == ["A", "Z"])

        await #expect(throws: ProviderError.httpStatus(url: "https://example.test/missing", statusCode: 404)) {
            _ = try await HTTPProvider<String>.text("https://example.test/missing").load(in: ctx)
        }

        let textFile = FileProvider<String>.text("notes/a.txt", in: .content)
        #expect(textFile.watchedPaths == ["content/notes/a.txt"])
        #expect(try await textFile.load(in: ctx) == "alpha")

        let dirProvider = DirectoryProvider<String>(
            directory: "content",
            fileExtension: "txt",
            recursive: true
        ) {
            _,
            _,
            data in String(data: data, encoding: .utf8)
        }
        #expect(dirProvider.watchedPaths == ["content"])
        let scanned = try await dirProvider.load(in: ctx)
        #expect(scanned == ["alpha", "beta"])
    }

    @Test("NotFoundPlayground builds with 0 SiteAuditor findings and route-scoped /404.html CSP + SRI")
    func notFoundPlaygroundAuditAndScopedCSP() throws {
        let fm = FileManager.default
        let outDir = fm.temporaryDirectory.appendingPathComponent("esperluette-v061-nf-\(UUID().uuidString)")
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outDir) }

        var cfg = SiteConfiguration(
            title: "StoreSite",
            summary: "Verifies NotFoundPlayground.",
            host: "stores.example",
            locales: [.english],
            styleSheet: ThemeStyleSheet.base
        )
        cfg.agentDiscovery.enabled = true
        cfg.agentDiscovery.emitCloudflareWorker = true

        let ctx = SiteBuildContext(rootDirectory: outDir.path, outputDirectory: outDir.path, configuration: cfg)
        let pages = SiteBuildContext.$current.withValue(ctx) {
            ctx.page(StoreHomePage()) + ctx.page(Playground404Page())
        }
        let report = try SiteBuilder.build(
            pages: pages,
            config: SiteBuildConfig(configuration: cfg, emitSpeculationRules: false),
            outputDirectory: outDir.path
        )
        #expect(report.auditFindings.isEmpty)

        let html404 = try String(contentsOf: outDir.appendingPathComponent("404.html"), encoding: .utf8)
        #expect(html404.contains("data-nf-root"))
        #expect(html404.contains("/assets/js/not-found."))
        #expect(html404.contains("integrity=\"sha256-"))

        let headers = try String(contentsOf: outDir.appendingPathComponent("_headers"), encoding: .utf8)
        #expect(headers.contains("/*\n  Content-Security-Policy:"))
        #expect(headers.contains("script-src 'none'"))
        #expect(headers.contains("\n/404.html\n  ! Content-Security-Policy"))

        let hiddenCheck = PageRenderer.render(
            HiddenTwinCheckPage(),
            scope: RenderScope(
                route: RouteContext(siteHost: "stores.example", siteBaseURL: "https://stores.example", path: "/twin")
            )
        )
        #expect(hiddenCheck.markdown.contains("Shown"))
        #expect(!hiddenCheck.markdown.contains("SecretHidden"))
        #expect(hiddenCheck.markdown.contains("ExplicitVisible"))
    }
}
