internal import Esperluette
internal import Foundation
internal import Testing

@Page("/")
private struct URLStyleHomePage: Page {
    var metadata: PageMetadata { PageMetadata(title: "Home", description: "Home") }
    var body: some View {
        main {
            h1("Home")
            SiteLink(to: URLStyleAboutPage.self) { "About" }
            SiteNavLink(to: URLStyleDocsPage.self) { "Docs" }
        }
    }
}

@Page("/about", aliases: ["/bio"])
private struct URLStyleAboutPage: Page {
    var metadata: PageMetadata { PageMetadata(title: "About", description: "About") }
    var body: some View {
        main {
            h1("About")
            SiteLink(to: URLStyleHomePage.self) { "Home" }
        }
    }
}

@Page("/docs")
private struct URLStyleDocsPage: Page {
    var metadata: PageMetadata { PageMetadata(title: "Docs", description: "Docs") }
    var body: some View {
        main {
            h1("Docs")
            SiteLink(to: URLStyleAboutPage.self) { "About" }
        }
    }
}

@Suite("URLStyle configuration (.none default vs .trailingSlash)")
struct URLStyleTests {
    @Test("RoutePath.format preserves root and file paths while appending '/' only under .trailingSlash")
    func formatRules() {
        #expect(RoutePath.format("/", style: .none) == "/")
        #expect(RoutePath.format("/", style: .trailingSlash) == "/")
        #expect(RoutePath.format("/about", style: .none) == "/about")
        #expect(RoutePath.format("/about/", style: .none) == "/about")
        #expect(RoutePath.format("/about", style: .trailingSlash) == "/about/")
        #expect(RoutePath.format("/about/", style: .trailingSlash) == "/about/")
        #expect(RoutePath.format("/404.html", style: .trailingSlash) == "/404.html")
        #expect(RoutePath.format("/assets/app.js", style: .trailingSlash) == "/assets/app.js")
        #expect(RoutePath.format("/llms.txt", style: .trailingSlash) == "/llms.txt")
    }

    @Test("SiteConfiguration defaults urlStyle to .none and preserves slashless URLs")
    func defaultsToNone() {
        let cfg = SiteConfiguration(title: "T", summary: "S", host: "example.com")
        #expect(cfg.urlStyle == .none)

        let ctx = RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/about")
        #expect(ctx.path == "/about")
        #expect(ctx.href(URLStyleAboutPage.self) == "/about")
        #expect(ctx.canonicalURL == "https://example.com/about")
    }

    @Test("SiteBuilder with urlStyle = .trailingSlash emits trailing-slash links, canonicals, sitemaps & redirects")
    func trailingSlashEndToEnd() throws {
        let outDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("esp-urlstyle-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outDir) }

        let cfg = SiteConfiguration(
            title: "Demo",
            summary: "Demo",
            host: "g-cqd.github.io",
            baseURL: "https://g-cqd.github.io/demo"
        ) {
            $0.hosting = .githubPages
            $0.urlStyle = .trailingSlash
        }
        let buildCtx = SiteBuildContext(rootDirectory: outDir.path, outputDirectory: outDir.path, configuration: cfg)
        let pages =
            buildCtx.page(URLStyleHomePage())
            + buildCtx.page(URLStyleAboutPage())
            + buildCtx.page(URLStyleDocsPage())
        let buildConfig = SiteBuildConfig(configuration: cfg, mode: .release)

        let report = try SiteBuilder.build(pages: pages, config: buildConfig, outputDirectory: outDir.path)
        #expect(!report.hasErrors, "unexpected audit errors: \(report.auditFindings)")

        let homeHTML = try String(contentsOf: outDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(homeHTML.contains(#"href="/demo/about/""#))
        #expect(homeHTML.contains(#"href="/demo/docs/""#))
        #expect(homeHTML.contains(#"rel="canonical" href="https://g-cqd.github.io/demo/""#))

        let aboutHTML = try String(contentsOf: outDir.appendingPathComponent("about/index.html"), encoding: .utf8)
        #expect(aboutHTML.contains(#"rel="canonical" href="https://g-cqd.github.io/demo/about/""#))
        #expect(aboutHTML.contains(#"href="/demo/""#))

        let sitemap = try String(contentsOf: outDir.appendingPathComponent("sitemap-pages.xml"), encoding: .utf8)
        #expect(sitemap.contains("<loc>https://g-cqd.github.io/demo/about/</loc>"))
        #expect(sitemap.contains("<loc>https://g-cqd.github.io/demo/docs/</loc>"))

        let redirectStub = try String(contentsOf: outDir.appendingPathComponent("bio/index.html"), encoding: .utf8)
        #expect(redirectStub.contains(#"url=/demo/about/"#))
        #expect(redirectStub.contains(#"href="https://g-cqd.github.io/demo/about/""#))
    }
}
