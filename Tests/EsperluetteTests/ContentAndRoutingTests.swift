import Esperluette
import Foundation
import Testing

@Page("/")
private struct StarterHome {
    @Environment(\.localeIdentifier) private var locale
    var metadata: PageMetadata { PageMetadata(title: "Home \(locale.code)", description: "Starter home.") }
    var body: some View { main { h1("Home \(locale.code)") } }
}

@Page(error: .notFound)
private struct StarterNotFound {
    var metadata: PageMetadata { PageMetadata(title: "404", description: "Not found.") }
    var body: some View { main { h1("404") } }
}

private struct StarterPostPage: Page {
    static let routePath = "/blog"
    let entry: ContentEntry
    var metadata: PageMetadata { PageMetadata(title: entry.title, description: entry.summary) }
    var body: some View {
        main {
            h1(entry.title)
            MarkdownView(entry.bodyMarkdown)
        }
    }
}

private struct SampleJSONData: Decodable, Sendable, Equatable {
    let count: Int
}

@Suite("Pillar 3 · Declarative Routes, ContentCollection, Feeds & BuildDataCache")
struct ContentAndRoutingTests {
    @Test("SiteRouteBuilder expands @Page values directly with localization & unlocalized overrides")
    func declarativePageRouting() {
        let cfg = SiteConfiguration(
            title: "Starter",
            summary: "Minimal Esperluette 2.0 site.",
            host: "starter.example",
            locales: [.english, .french]
        )
        let ctx = SiteBuildContext(rootDirectory: "/tmp", outputDirectory: "/tmp/out", configuration: cfg)

        @SiteRouteBuilder
        func buildRoutes() -> [SitePageEntry] {
            StarterHome()
            StarterNotFound()
        }

        let entries = SiteBuildContext.$current.withValue(ctx) { buildRoutes() }
        let paths = entries.map(\.route.path)
        #expect(paths == ["/", "/fr/", "/404"])
        #expect(entries[0].route.alternateLocales == [.english: "/", .french: "/fr/"])
        #expect(entries[2].section == .error)
        #expect(entries[2].pageKind == .error(.notFound))
    }

    @Test("ContentCollection parses front matter, filters drafts, sorts newest-first, and feeds RSS/Atom")
    func contentCollectionAndFeeds() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-col-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let postsDir = tmp.appendingPathComponent("_posts")
        try FileManager.default.createDirectory(at: postsDir, withIntermediateDirectories: true)

        try """
        ---
        title: "First Post"
        summary: "Intro to Esperluette."
        tags: [swift, ssg]
        ---

        Hello **world** from Esperluette.
        """
        .write(to: postsDir.appendingPathComponent("2025-01-10-first-post.md"), atomically: true, encoding: .utf8)

        try """
        ---
        title: Second Post
        description: Newer entry.
        tags:
          - swift
          - web
        ---

        Body copy here.
        """
        .write(to: postsDir.appendingPathComponent("2026-06-15-second-post.md"), atomically: true, encoding: .utf8)

        try """
        ---
        title: Draft Entry
        draft: true
        ---
        Hidden draft.
        """
        .write(to: postsDir.appendingPathComponent("2026-12-01-draft.md"), atomically: true, encoding: .utf8)

        try #"{"count":42}"#.write(to: tmp.appendingPathComponent("data.json"), atomically: true, encoding: .utf8)

        let cfg = SiteConfiguration(title: "Blog", summary: "Notes.", host: "blog.example")
        let ctx = SiteBuildContext(
            rootDirectory: tmp.path,
            outputDirectory: tmp.appendingPathComponent("dist").path,
            configuration: cfg
        )

        let collection = try ContentCollection.load(from: "_posts", in: ctx, routePrefix: "/blog")
        #expect(collection.entries.count == 2)
        #expect(collection.entries[0].slug == "second-post")
        #expect(collection.entries[0].path == "/blog/second-post")
        #expect(collection.entries[0].tags == ["swift", "web"])
        #expect(collection.entries[1].slug == "first-post")
        #expect(collection.entries[1].date == "2025-01-10")
        #expect(collection.entries[1].readingMinutes == 1)

        let grouped = collection.groupedByTag()
        #expect(grouped.first { $0.tag == "swift" }?.entries.count == 2)

        let pages = collection.pages(in: ctx) { StarterPostPage(entry: $0) }
        #expect(pages.count == 2)

        let items = collection.feedItems(baseURL: cfg.baseURL)
        let rssChannel = FeedChannel(configuration: cfg, feedPath: "/feed.xml")
        let rss = FeedGenerator.renderRSS(channel: rssChannel, items: items)
        #expect(rss.contains("<rss version=\"2.0\""))
        #expect(rss.contains("<title>Second Post</title>"))
        #expect(rss.contains("<link>https://blog.example/blog/second-post</link>"))
        #expect(rss.contains("<pubDate>Mon, 15 Jun 2026 00:00:00 GMT</pubDate>"))

        let atomChannel = FeedChannel(configuration: cfg, feedPath: "/atom.xml")
        let atom = FeedGenerator.renderAtom(channel: atomChannel, items: items)
        #expect(atom.contains(#"<feed xmlns="http://www.w3.org/2005/Atom">"#))
        #expect(atom.contains("<updated>2026-06-15T00:00:00Z</updated>"))

        // BuildDataCache decodes JSON once per build session
        let decoded1 = try ctx.loadJSON(SampleJSONData.self, from: "data.json")
        try FileManager.default.removeItem(at: tmp.appendingPathComponent("data.json"))
        let decoded2 = try ctx.loadJSON(SampleJSONData.self, from: "data.json")
        #expect(decoded1 == SampleJSONData(count: 42))
        #expect(decoded2 == decoded1)
    }
}
