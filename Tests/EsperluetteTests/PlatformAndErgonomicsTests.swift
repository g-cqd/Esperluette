internal import Esperluette
internal import Foundation
internal import Testing

@Page("/localized-demo")
private struct LocalizedEnvMetaPage {
    @Environment(\.localeIdentifier) private var locale

    var metadata: PageMetadata {
        PageMetadata(
            title: .localized(LocalizedResource("demo.title")),
            description: LocalizedResource("demo.desc").localized()
        )
    }

    var body: some View {
        let heading = LocalizedResource("demo.title").localized()
        SiteShell {
            a("Home", href: "/")
        } content: {
            h1(heading)
            p(locale.languageCode)
            SiteLocaleSwitcher.englishFrench(alternatePath: "/fr/custom")
        }
    }
}

@Suite("Esperluette · Ergonomics & Platform Capabilities (0.3.0)")
struct PlatformAndErgonomicsTests {
    @Test(
        "@Page implicit @ViewBuilder, @Environment + LocalizedResource.localized() in Page.metadata, and SiteLocaleSwitcher(alternatePath:)"
    )
    func pageMacroMetadataAndLocaleSwitcher() throws {
        let catalog = StringCatalog(
            sourceLanguage: "en",
            strings: [
                "demo.title": .init(
                    localizations: [
                        "en": .init(stringUnit: .init(state: "translated", value: "Demo Title")),
                        "fr": .init(stringUnit: .init(state: "translated", value: "Titre Démo"))
                    ]
                ),
                "demo.desc": .init(
                    localizations: [
                        "en": .init(stringUnit: .init(state: "translated", value: "English description")),
                        "fr": .init(stringUnit: .init(state: "translated", value: "Description : française"))
                    ]
                )
            ]
        )
        var reg = StringCatalogRegistry()
        reg.register(catalog)
        var env = EnvironmentValues()
        env.stringCatalogs = reg

        let routeFR = RouteContext(
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            path: "/fr/localized-demo",
            locale: .french,
            defaultLocale: .english,
            alternateLocales: [.english: "/localized-demo", .french: "/fr/localized-demo"]
        )
        let entry = SitePageEntry(LocalizedEnvMetaPage(), route: routeFR)
        let scope = RenderScope(environment: env, route: routeFR, mode: .debug)
        let (meta, rendered) = entry.render(scope, [:], nil, nil)

        #expect(meta.title == "Titre Démo")
        #expect(meta.description == "Description\u{202F}: française")
        #expect(rendered.html.contains("<h1>Titre Démo</h1>"))
        #expect(rendered.html.contains("href=\"/fr/custom\""))
    }

    @Test("StringSymbolGenerator emits LocalizedStrings helper when emitHelper is enabled")
    func generatedLocalizedStringsHelper() {
        let catalog = StringCatalog(
            sourceLanguage: "en",
            strings: [
                "hero.title": .init(
                    localizations: [
                        "en": .init(stringUnit: .init(state: "translated", value: "Hello"))
                    ]
                )
            ]
        )
        let src = StringSymbolGenerator.generate(catalog: catalog, table: "Localizable", emitHelper: true)
        #expect(src.contains("internal static var heroTitle: LocalizedResource"))
        #expect(src.contains("internal enum LocalizedStrings"))
        #expect(src.contains("StringCatalog.loadBundled(named: \"Localizable\")"))
    }

    @Test("ResponsiveImage renders multi-format <picture> with 3-shape SVG LQIP background")
    func responsiveImageWithLQIP() {
        let img = ResponsiveImage(
            src: "/assets/hero.jpg",
            alt: "Mountain ridge",
            width: 1200,
            height: 800,
            options: .init(
                sources: [
                    .jxl("/assets/hero.jxl"),
                    .avif("/assets/hero.avif"),
                    .webp("/assets/hero.webp")
                ],
                loading: .eager,
                fetchPriority: .high,
                lqip: .threeShape(base: "#1a202c", primary: "#4a5568", secondary: "#cbd5e0")
            )
        )
        let route = RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/")
        let scope = RenderScope(environment: EnvironmentValues(), route: route, mode: .debug)
        var session = RenderSession(cssClassMap: [:])
        ViewRenderer.render(img, into: &session, scope: scope)
        let html = session.html.string

        #expect(html.contains("<span class=\"es-picture-frame\">"))
        #expect(html.contains("class=\"es-picture-lqip\""))
        #expect(html.contains("aria-hidden=\"true\""))
        #expect(html.contains("<feGaussianBlur stdDeviation=\"3\"/>"))
        #expect(html.contains("<picture class=\"es-picture\">"))
        #expect(html.contains("type=\"image/jxl\""))
        #expect(html.contains("type=\"image/avif\""))
        #expect(html.contains("type=\"image/webp\""))
        #expect(html.contains("width=\"1200\" height=\"800\""))
        #expect(html.contains("fetchpriority=\"high\""))
        #expect(!html.contains("style="))
        #expect(
            LQIPPlaceholder.threeShape(base: "#111", primary: "#222", secondary: "#333").dataURI
                .hasPrefix("data:image/svg+xml;base64,")
        )
    }

    @Test("ContentCollection pagination, localized collections, includeDrafts, SearchIndex & auditDirectory")
    func contentCollectionV2AndAuditDirectory() throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("esperluette-v03-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tmp) }
        try fm.createDirectory(at: tmp.appendingPathComponent("posts/en"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tmp.appendingPathComponent("posts/fr"), withIntermediateDirectories: true)

        let post1EN = "---\ntitle: First Post\ndate: 2026-04-01\nsummary: Alpha summary\ntags: [swift]\n---\nBody one."
        let post2EN = "---\ntitle: Second Post\ndate: 2026-03-01\nsummary: Beta summary\ntags: [css]\n---\nBody two."
        let draftEN = "---\ntitle: Draft Post\ndate: 2026-04-10\ndraft: true\n---\nWIP."
        let post1FR =
            "---\ntitle: Premier Article\ndate: 2026-04-01\nsummary: Résumé alpha\ntags: [swift]\n---\nCorps un."

        try post1EN.write(
            to: tmp.appendingPathComponent("posts/en/2026-04-01-first.md"),
            atomically: true,
            encoding: .utf8
        )
        try post2EN.write(
            to: tmp.appendingPathComponent("posts/en/2026-03-01-second.md"),
            atomically: true,
            encoding: .utf8
        )
        try draftEN.write(
            to: tmp.appendingPathComponent("posts/en/2026-04-10-wip.md"),
            atomically: true,
            encoding: .utf8
        )
        try post1FR.write(
            to: tmp.appendingPathComponent("posts/fr/2026-04-01-first.md"),
            atomically: true,
            encoding: .utf8
        )

        let cfg = SiteConfiguration(
            title: "Test",
            summary: "Summary",
            host: "test.example.com",
            locales: [.english, .french]
        )
        let outDir = tmp.appendingPathComponent("dist").path
        let prodCtx = SiteBuildContext(rootDirectory: tmp.path, outputDirectory: outDir, configuration: cfg)
        let devCtx = SiteBuildContext(
            rootDirectory: tmp.path,
            outputDirectory: outDir,
            configuration: cfg,
            includeDrafts: true
        )

        // Draft exclusion vs context.includeDrafts
        let prodEN = try ContentCollection.load(from: "posts/en", in: prodCtx, routePrefix: "/posts")
        let devEN = try ContentCollection.load(from: "posts/en", in: devCtx, routePrefix: "/posts")
        #expect(prodEN.entries.count == 2)
        #expect(devEN.entries.count == 3)

        // Pagination (2 posts, 1 per page)
        let slices = prodEN.paginated(perPage: 1, firstPagePath: "/posts", pagePathPrefix: "/posts/page")
        #expect(slices.count == 2)
        #expect(slices[0].path == "/posts")
        #expect(slices[0].previousPath == nil)
        #expect(slices[0].nextPath == "/posts/page/2")
        #expect(slices[1].path == "/posts/page/2")
        #expect(slices[1].previousPath == "/posts")
        #expect(slices[1].nextPath == nil)

        // Localized collection pairs EN + FR by slug with alternateLocales
        let localized = try ContentCollection.loadLocalized(from: "posts", in: prodCtx, routePrefix: "/posts")
        #expect(localized[.english].entries.count == 2)
        #expect(localized[.french].entries.count == 1)
        let routed = localized.pages(in: prodCtx) { _, _ in LocalizedEnvMetaPage() }
        let firstENRoute = routed.first { $0.route.path == "/posts/first" }?.route
        #expect(firstENRoute?.alternatePath(for: .french) == "/fr/posts/first")

        // SearchIndex JSON encoding
        let indexBytes = try SearchIndexGenerator.encode(entries: prodEN.entries)
        let indexJSON = String(decoding: indexBytes, as: UTF8.self)
        #expect(indexJSON.contains("First Post"))
        #expect(indexJSON.contains("/posts/first"))
        #expect(indexJSON.contains("Body one."))

        // SiteAuditor.auditDirectory on a clean emitted directory
        try fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        let validHTML =
            "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>OK</title>"
            + "<meta name=\"description\" content=\"Clean test page.\"></head>"
            + "<body><main><h1>OK</h1></main></body></html>"
        try validHTML.write(toFile: "\(outDir)/index.html", atomically: true, encoding: .utf8)
        let report = try SiteAuditor.auditDirectory(outDir, siteHost: "test.example.com")
        #expect(report.pageCount == 1)
        #expect(report.findings.isEmpty)
    }

    @Test(
        "Core & HTML edge cases: LocaleIdentifier, HTMLNode modifiers, MarkdownTwin tables/pre, SVGPath, ObfuscatedText, SVGDeduplicator"
    )
    func coreAndHTMLEdgeCases() {
        // LocaleIdentifier underscore & hyphen normalization + foundationLocale
        let frFR = LocaleIdentifier("fr_FR")
        let enGB = LocaleIdentifier("en-GB")
        let bareEN = LocaleIdentifier("en")
        #expect(frFR.languageCode == "fr")
        #expect(frFR.foundationLocale.identifier == "fr_FR")
        #expect(enGB.languageCode == "en")
        #expect(enGB.foundationLocale.identifier == "en-GB")
        #expect(bareEN.languageCode == "en")
        #expect(bareEN.foundationLocale.identifier == "en_US")

        // HTMLNode conditional modifiers, checked, and img default decoding
        let route = RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/")
        let scope = RenderScope(environment: EnvironmentValues(), route: route, mode: .debug)
        let condView = HTMLFlow {
            div { "A" }
                .attr(when: true, .id("kept"))
                .attr(when: false, .id("dropped"))
                .class(when: true, CSSClass("on"))
                .class(when: false, CSSClass("off"))
            input(type: "checkbox").checked(true)
            input(type: "checkbox").checked(false)
            img(src: "/pic.png", alt: "Pic", width: 10, height: 10)
            ObfuscatedText("a@b.test", ariaLabel: "")
            ObfuscatedText("c@d.test", ariaLabel: "Contact C")
        }
        var session = RenderSession(cssClassMap: [:])
        ViewRenderer.render(condView, into: &session, scope: scope)
        let html = session.html.string
        #expect(html.contains("id=\"kept\""))
        #expect(!html.contains("id=\"dropped\""))
        #expect(html.contains("class=\"on\""))
        #expect(!html.contains("class=\"off\""))
        #expect(html.contains("checked"))
        #expect(html.contains("decoding=\"async\""))
        #expect(html.contains("aria-label=\"Contact C\""))

        // MarkdownTwinEmitter: tables, pre, links, aria-hidden true vs false, nested lists
        let twinView = HTMLFlow {
            table {
                tr {
                    th { "Col A" }
                    th { "Col B" }
                }
                tr {
                    td { "Val 1" }
                    td { "Val 2" }
                }
            }
            pre { code { "let x = 1\nlet y = 2" } }
            ul {
                li {
                    "Outer"
                    ul { li { "Inner" } }
                }
            }
            span("Visible").attr(.ariaHidden(false))
            span("Hidden").ariaHidden()
        }
        var twinSession = RenderSession(cssClassMap: [:])
        ViewRenderer.render(twinView, into: &twinSession, scope: scope)
        #expect(twinSession.markdown.contains("| Col A | Col B |"))
        #expect(twinSession.markdown.contains("| --- | --- |"))
        #expect(twinSession.markdown.contains("| Val 1 | Val 2 |"))
        #expect(twinSession.markdown.contains("let x = 1"))
        #expect(twinSession.markdown.contains("Visible"))
        #expect(!twinSession.markdown.contains("Hidden"))

        // SVGPath monotoneArea edge cases (short, flat, inflection, negative) & Visvalingam simplification
        #expect(SVGPath.monotoneArea(values: []) == nil)
        #expect(SVGPath.monotoneArea(values: [5]) == nil)
        let spark = SVGPath.monotoneArea(values: [0, 10, 10, 2, 8, 0])
        #expect(spark?.hasPrefix("M0,") == true)
        #expect(spark?.contains("C") == true)
        let simplified = SVGPath.simplified(
            points: [
                SVGPoint(x: 0, y: 0), SVGPoint(x: 1, y: 0.01), SVGPoint(x: 2, y: 0),
                SVGPoint(x: 3, y: 10), SVGPoint(x: 4, y: 0)
            ],
            minTriangleArea: 0.5
        )
        #expect(simplified.count < 5 && simplified.count >= 3)
        #expect(
            SVGPath.simplified(points: [SVGPoint(x: 0, y: 0), SVGPoint(x: 1, y: 1)], minTriangleArea: 0.5).count == 2
        )
        #expect(
            SVGPath.simplified(
                points: [SVGPoint(x: 0, y: 0), SVGPoint(x: 1, y: 1), SVGPoint(x: 2, y: 0)],
                minTriangleArea: 0
            )
            .count == 3
        )

        // SVGDeduplicator preserves nested <svg> verbatim while still deduplicating following repeated SVGs
        let nested = "<svg viewBox=\"0 0 24 24\"><svg viewBox=\"0 0 12 12\"><path d=\"M0 0\"/></svg></svg>"
        let icon = "<svg viewBox=\"0 0 16 16\"><path d=\"M0 0 L16 16\"/></svg>"
        let dedup = SVGDeduplicator.deduplicate(nested + icon + icon)
        #expect(dedup.contains(nested))
        #expect(dedup.contains("<symbol id=\""))
        #expect(dedup.contains("<use href=\"#"))
    }
}
