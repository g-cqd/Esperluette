internal import Esperluette

@main
struct MarkdownBlogSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Esperluette Journal",
            summary:
                "Engineering notes demonstrating ContentCollection, MarkdownView, pagination, search, and RSS/Atom feeds.",
            host: "blog.example.com",
            styleSheet: BlogTheme.styleSheet
        ) {
            $0.additionalKnownPaths = ["/feed.xml", "/atom.xml", "/search-index.json"]
        }
    }

    func routes(in context: SiteBuildContext) throws -> [SitePageEntry] {
        let posts = try ContentCollection.load(from: "content/posts", in: context, routePrefix: "/posts")

        for slice in posts.paginated(perPage: 10, firstPagePath: "/", pagePathPrefix: "/page") {
            SitePageEntry(BlogIndexPage(page: slice), route: context.route(slice.path), section: "pages")
        }
        posts.pages(in: context, section: "posts") { PostPage(entry: $0) }
        for group in posts.groupedByTag() {
            SitePageEntry(
                TagPage(tag: group.tag, entries: group.entries),
                route: context.route("/tags/\(group.tag)"),
                section: "tags"
            )
        }
    }

    func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact] {
        let posts = try ContentCollection.load(from: "content/posts", in: context, routePrefix: "/posts")
        let items = posts.feedItems(baseURL: context.configuration.identity.baseURL)
        SiteArtifact.rssFeed(path: "feed.xml", items: items)
        SiteArtifact.atomFeed(path: "atom.xml", items: items)
        SiteArtifact.searchIndex(path: "search-index.json", entries: posts.entries)
    }
}

struct BlogIndexPage: Page {
    static let routePath = "/"
    let page: ContentPage

    var metadata: PageMetadata {
        PageMetadata(
            title: page.pageNumber == 1 ? "Esperluette Journal" : "Page \(page.pageNumber) · Esperluette Journal",
            description: "Articles on Swift static site generation, CSS tree-shaking, and web standards."
        )
    }

    var body: some View {
        SiteShell {
            BlogHeader()
        } content: {
            h1("Journal")
            DisclosureGroup("Browse all posts in a compact table") {
                Table(
                    headers: ["Title", "Date", "Read"],
                    overflow: .scroll,
                    density: .compact,
                    scrollLabel: "Journal archive"
                ) {
                    for entry in page.entries {
                        TableRow {
                            TableCell { a(entry.title, href: entry.path) }
                            TableCell(entry.date ?? "—", wrapping: .nowrap)
                            TableCell("\(entry.readingMinutes) min", alignment: .trailing, wrapping: .nowrap)
                        }
                    }
                }
            }
            PostSummaryList(entries: page.entries)
            if page.previousPath != nil || page.nextPath != nil {
                nav {
                    if let prev = page.previousPath { a("Newer posts", href: prev) }
                    if let next = page.nextPath { a("Older posts", href: next) }
                }
                .ariaLabel("Pagination")
            }
            BlogFooter()
        }
    }
}

struct PostPage: Page {
    static let routePath = "/posts"
    let entry: ContentEntry

    var metadata: PageMetadata {
        let posting = SchemaBlogPosting(
            headline: entry.title,
            description: entry.summary,
            datePublished: entry.date ?? "2026-01-01",
            inLanguage: "en",
            url: "https://blog.example.com\(entry.path)",
            author: .person(name: "Esperluette Authors", url: "https://blog.example.com")
        )
        return PageMetadata(
            title: "\(entry.title) · Esperluette Journal",
            description: entry.summary,
            openGraphType: "article",
            jsonLD: [JSONLDEncoder.encode(posting)]
        )
    }

    var body: some View {
        SiteShell {
            BlogHeader()
        } content: {
            article {
                HeadingGroup(
                    entry.title,
                    level: 1,
                    eyebrow: "\(entry.date ?? "") · \(entry.readingMinutes) min read",
                    subtitle: entry.summary.isEmpty ? nil : entry.summary
                )
                if !entry.tags.isEmpty {
                    div {
                        for tag in entry.tags {
                            a("#\(tag)", href: "/tags/\(tag)").class(BlogTokens.tagPill)
                        }
                    }
                    .class(BlogTokens.tagRow)
                }
                MarkdownView(entry.bodyMarkdown, classes: .class(BlogTokens.prose))
            }
            BlogFooter()
        }
    }
}

struct TagPage: Page {
    static let routePath = "/tags"
    let tag: String
    let entries: [ContentEntry]

    var metadata: PageMetadata {
        PageMetadata(title: "#\(tag) · Esperluette Journal", description: "Posts tagged \(tag).")
    }

    var body: some View {
        SiteShell {
            BlogHeader()
        } content: {
            h1("#\(tag)")
            PostSummaryList(entries: entries)
            p { a("All posts", href: "/") }
            BlogFooter()
        }
    }
}
