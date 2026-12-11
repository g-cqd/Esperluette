import Esperluette
import Foundation
import Testing

@Page("/")
private struct NavHomePage: Page {
    enum Anchor: String, PageAnchor {
        case apps
        case lab
    }

    var metadata: PageMetadata { PageMetadata(title: "Home", description: "Typed nav home.") }
    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            h1("Home")
            SiteLedgerSection(anchor: Anchor.lab, title: "Lab") {
                p("Lab projects.")
            }
            p {
                SiteLink(to: NavHomePage.self, anchor: .lab) { "Jump to Lab" }
                SiteLink(to: NavArchivePage.self) { "Archive" }
            }
        }
    }
}

@Page("/about", aliases: ["/cv"])
private struct NavAboutPage: Page {
    static func navigationTitle(for locale: LocaleIdentifier) -> String? {
        locale.languageCode == "fr" ? "À propos" : "About"
    }

    var metadata: PageMetadata { PageMetadata(title: "About", description: "About page.") }
    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            h1("About")
            p { SiteLink(to: NavATSPage.self) { "ATS" } }
        }
    }
}

@Page("ats", parent: NavAboutPage.self)
private struct NavATSPage: Page {
    var metadata: PageMetadata { PageMetadata(title: "ATS", description: "Nested ATS page.") }
    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            SiteBreadcrumbs(currentTitle: "ATS")
            h1("ATS")
        }
    }
}

@Page("/archive", localized: false, section: .archive)
private struct NavArchivePage: Page {
    static func navigationTitle(for _: LocaleIdentifier) -> String? { "Archive" }
    var metadata: PageMetadata { PageMetadata(title: "Archive", description: "Unlocalized archive.") }
    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            h1("Archive")
        }
    }
}

private struct NavPostRoute: SiteRoute {
    let slug: String
    var routePath: String { "/posts/\(slug)" }
    var isLocalized: Bool { false }
}

@Page(parent: NavArchivePage.self, section: .archive)
private struct NavArticlePage: DynamicPage {
    let route: NavPostRoute
    let pageLocale: LocaleIdentifier? = .english
    var metadata: PageMetadata { PageMetadata(title: route.slug, description: "Article.") }
    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            h1(route.slug)
        }
    }
}

private struct NavLabRoute: SiteRoute {
    let slug: String
    var routePath: String { "/lab/\(slug)" }
}

private struct NavLabPage: DynamicPage {
    let route: NavLabRoute
    let instanceAliases: [RouteAlias]
    var metadata: PageMetadata { PageMetadata(title: route.slug, description: "Lab app.") }
    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            h1(route.slug)
        }
    }
}

@Page(error: .notFound)
private struct NavNotFoundPage: Page {
    var metadata: PageMetadata {
        PageMetadata(
            title: "404",
            description: "Not found.",
            scripts: [.inline("window.__nf = 1;")]
        )
    }

    var body: some View {
        SiteShell {
            NavHeader()
        } content: {
            h1("404")
        }
    }
}

private struct NavHeader: View {
    var body: some View {
        HTMLFlow {
            SiteBrandLink(mode: .chevronBack) { "Brand" }
            nav {
                SiteNavLink(to: NavHomePage.self) { "Home" }
                SiteNavLink(to: NavAboutPage.self) { "About" }
                SiteNavLink(to: NavArchivePage.self) { "Archive" }
            }
            .ariaLabel("Main")
        }
    }
}

@Suite("Esperluette 0.5.0 · Compile-Time Typed Navigation, RouteNode, @Page(error:) & Alias Generators")
struct V050TypedNavigationTests {
    @Test("Relative child composition, RouteNode ancestry, SiteNavLink subtree active & parent-aware SiteBrandLink")
    func nestedHierarchyAndNavigation() throws {
        #expect(NavATSPage.routePath == "/about/ats")
        #expect(NavATSPage.relativeRouteSegment == "ats")
        #expect(NavNotFoundPage.routePath == "/404")
        #expect(NavNotFoundPage.pageKind == .error(.notFound))
        #expect(NavNotFoundPage.routeSection == .error)
        #expect(!NavNotFoundPage.isLocalized)

        let fm = FileManager.default
        let outDir = fm.temporaryDirectory.appendingPathComponent("esperluette-v050-nav-\(UUID().uuidString)")
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outDir) }

        var cfg = SiteConfiguration(
            title: "Typed Nav",
            summary: "Verifies typed navigation & aliases.",
            host: "nav.example",
            locales: [.english, .french],
            styleSheet: ThemeStyleSheet.base
        )
        cfg.aliasGenerators.append(.stripPrefix("/lab"))
        cfg.agentDiscovery.enabled = true
        cfg.agentDiscovery.emitCloudflareWorker = true

        let ctx = SiteBuildContext(rootDirectory: outDir.path, outputDirectory: outDir.path, configuration: cfg)

        @SiteRouteBuilder
        func buildRoutes() -> [SitePageEntry] {
            NavHomePage()
            NavAboutPage()
                .children {
                    NavATSPage()
                }
            NavArchivePage()
                .children {
                    NavArticlePage(route: NavPostRoute(slug: "hello"))
                }
            NavLabPage(route: NavLabRoute(slug: "pasitea"), instanceAliases: ["/old-pasitea"])
            NavNotFoundPage()
        }

        let pages = SiteBuildContext.$current.withValue(ctx) { buildRoutes() }
        let buildConfig = SiteBuildConfig(configuration: cfg, emitSpeculationRules: false)

        let report = try SiteBuilder.build(pages: pages, config: buildConfig, outputDirectory: outDir.path)
        #expect(report.auditFindings.isEmpty)

        // 1. Home (FR) links to unlocalized Archive without /fr prefix and uses typed anchor #lab.
        let frHome = try String(contentsOf: outDir.appendingPathComponent("fr/index.html"), encoding: .utf8)
        #expect(frHome.contains("href=\"/fr/#lab\""))
        #expect(frHome.contains("href=\"/archive\""))
        #expect(frHome.contains("id=\"lab\""))

        // 2. Nested /about/ats & /fr/about/ats: SiteBrandLink points to parent (/about, /fr/about),
        //    SiteNavLink(NavAboutPage.self) has aria-current="page", breadcrumbs include About.
        let enATS = try String(contentsOf: outDir.appendingPathComponent("about/ats/index.html"), encoding: .utf8)
        #expect(enATS.contains("href=\"/about\""))
        #expect(enATS.contains("aria-current=\"page\">About</a>"))
        #expect(!enATS.contains("aria-current=\"page\">Home</a>"))
        #expect(enATS.contains("aria-label=\"Breadcrumb\""))

        let frATS = try String(contentsOf: outDir.appendingPathComponent("fr/about/ats/index.html"), encoding: .utf8)
        #expect(frATS.contains("href=\"/fr/about\""))
        #expect(frATS.contains("À propos"))

        // 3. Dynamic child ArticlePage under ArchivePage: SiteBrandLink goes back to /archive!
        let article = try String(contentsOf: outDir.appendingPathComponent("posts/hello/index.html"), encoding: .utf8)
        #expect(article.contains("href=\"/archive\""))

        // 4. @Page(error: .notFound) emits 404.html (not 404/index.html) and wires ROUTE_CSPS["/404.html"].
        #expect(fm.fileExists(atPath: outDir.appendingPathComponent("404.html").path))
        #expect(!fm.fileExists(atPath: outDir.appendingPathComponent("404/index.html").path))
        let headers = try String(contentsOf: outDir.appendingPathComponent("_headers"), encoding: .utf8)
        #expect(headers.contains("\n/404.html\n  ! Content-Security-Policy"))
        let worker = try String(contentsOf: outDir.appendingPathComponent("_worker.js"), encoding: .utf8)
        #expect(worker.contains("\"/404.html\""))

        // 5. Redirects: declared aliases, inherited parent aliases, default-locale prefixes, unlocalized prefixes & stripPrefix!
        let redirects = try String(contentsOf: outDir.appendingPathComponent("_redirects"), encoding: .utf8)
        #expect(redirects.contains("/cv /about 301"))
        #expect(redirects.contains("/en/cv /about 301"))
        #expect(redirects.contains("/fr/cv /fr/about 301"))
        #expect(redirects.contains("/cv/ats /about/ats 301"))
        #expect(redirects.contains("/en/cv/ats /about/ats 301"))
        #expect(redirects.contains("/fr/cv/ats /fr/about/ats 301"))
        #expect(redirects.contains("/en / 301"))
        #expect(redirects.contains("/en/about /about 301"))
        #expect(redirects.contains("/en/about/ats /about/ats 301"))
        #expect(redirects.contains("/en/archive /archive 301"))
        #expect(redirects.contains("/fr/archive /archive 301"))
        #expect(redirects.contains("/pasitea /lab/pasitea 301"))
        #expect(redirects.contains("/fr/pasitea /fr/lab/pasitea 301"))
        #expect(redirects.contains("/old-pasitea /lab/pasitea 301"))
        #expect(worker.contains("\"/cv/ats\":{\"status\":301,\"to\":\"/about/ats\"}"))
    }

    @Test("LocalePrefixStrategy.always prefixes default locale and redirects unprefixed paths")
    func alwaysPrefixedLocaleStrategy() throws {
        let fm = FileManager.default
        let outDir = fm.temporaryDirectory.appendingPathComponent("esperluette-v050-always-\(UUID().uuidString)")
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outDir) }

        var cfg = SiteConfiguration(
            title: "Always Prefixed",
            summary: "Verifies .always locale prefix strategy.",
            host: "prefixed.example",
            locales: [.english, .french],
            styleSheet: ThemeStyleSheet.base
        )
        cfg.localePrefixStrategy = .always

        let ctx = SiteBuildContext(rootDirectory: outDir.path, outputDirectory: outDir.path, configuration: cfg)

        @SiteRouteBuilder
        func buildPrefixedRoutes() -> [SitePageEntry] {
            NavHomePage()
            NavAboutPage()
                .children {
                    NavATSPage()
                }
            NavArchivePage()
        }

        let pages = SiteBuildContext.$current.withValue(ctx) { buildPrefixedRoutes() }
        let buildConfig = SiteBuildConfig(configuration: cfg, emitSpeculationRules: false)
        let report = try SiteBuilder.build(pages: pages, config: buildConfig, outputDirectory: outDir.path)
        #expect(report.auditFindings.isEmpty)
        #expect(fm.fileExists(atPath: outDir.appendingPathComponent("en/index.html").path))
        #expect(fm.fileExists(atPath: outDir.appendingPathComponent("en/about/index.html").path))
        #expect(fm.fileExists(atPath: outDir.appendingPathComponent("en/about/ats/index.html").path))
        #expect(fm.fileExists(atPath: outDir.appendingPathComponent("fr/about/index.html").path))

        let redirects = try String(contentsOf: outDir.appendingPathComponent("_redirects"), encoding: .utf8)
        #expect(redirects.contains("/ /en/ 301"))
        #expect(redirects.contains("/about /en/about 301"))
        #expect(redirects.contains("/about/ats /en/about/ats 301"))
        #expect(redirects.contains("/en/cv /en/about 301"))
        #expect(redirects.contains("/fr/cv /fr/about 301"))
        #expect(redirects.contains("/en/cv/ats /en/about/ats 301"))
        #expect(redirects.contains("/fr/cv/ats /fr/about/ats 301"))
        #expect(redirects.contains("/en/archive /archive 301"))
        #expect(redirects.contains("/fr/archive /archive 301"))
    }

    @Test("Custom RouteAliasGenerator, duplicate route detection, and alias conflict reporting")
    func customAliasGeneratorAndAuditDiagnostics() throws {
        let fm = FileManager.default
        let outDir = fm.temporaryDirectory.appendingPathComponent("esperluette-v050-diag-\(UUID().uuidString)")
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outDir) }

        let customGen = RouteAliasGenerator { ctx in
            guard ctx.basePath == "/archive" else { return [] }
            return [RouteAlias("/old-blog", status: 308, localized: false)]
        }

        let aboutRoute = RouteContext(
            siteHost: "diag.example",
            siteBaseURL: "https://diag.example",
            path: "/about",
            pageTypeID: ObjectIdentifier(NavAboutPage.self)
        )
        let archiveRoute = RouteContext(
            siteHost: "diag.example",
            siteBaseURL: "https://diag.example",
            path: "/archive",
            pageTypeID: ObjectIdentifier(NavArchivePage.self)
        )

        let config = SiteBuildConfig(
            title: "Diag",
            summary: "Verifies route audit rules.",
            siteHost: "diag.example",
            siteBaseURL: "https://diag.example",
            styleSheet: ThemeStyleSheet.base,
            aliasGenerators: [.inheritParentAliases, customGen],
            emitSpeculationRules: false
        )

        let report = try SiteBuilder.build(
            pages: [
                SitePageEntry(NavAboutPage(), route: aboutRoute, aliases: ["/shared-alias"]),
                SitePageEntry(NavArchivePage(), route: archiveRoute, aliases: ["/shared-alias"]),
                SitePageEntry(NavArchivePage(), route: archiveRoute)
            ],
            config: config,
            outputDirectory: outDir.path
        )

        #expect(report.auditFindings.contains { $0.rule == "route.duplicate" })
        #expect(report.auditFindings.contains { $0.rule == "route.aliasConflict" })
        let redirects = try String(contentsOf: outDir.appendingPathComponent("_redirects"), encoding: .utf8)
        #expect(redirects.contains("/old-blog /archive 308"))
    }

    @Test("Core RoutePath, RouteContext, and RouteAliasGenerator edge cases")
    func coreEdgeCasesAndMultiLevelInheritance() {
        // RouteContext.parent on root vs depth-1 subpage
        let rootCtx = RouteContext(siteHost: "e.test", siteBaseURL: "https://e.test", path: "/")
        let subCtx = RouteContext(siteHost: "e.test", siteBaseURL: "https://e.test", path: "/about")
        #expect(rootCtx.parent == nil)
        #expect(subCtx.parent?.path == "/")

        // RouteContext.href(SiteRoute) localized vs unlocalized, with non-empty vs empty fragment
        struct FragmentRoute: SiteRoute {
            let routePath: String
            let isLocalized: Bool
            let fragment: String?
        }
        let frCtx = RouteContext(
            siteHost: "e.test",
            siteBaseURL: "https://e.test",
            path: "/fr/",
            locale: .french,
            defaultLocale: .english
        )
        #expect(
            frCtx.href(FragmentRoute(routePath: "/lab/a", isLocalized: true, fragment: "top"))
                == "/fr/lab/a#top"
        )
        #expect(
            frCtx.href(FragmentRoute(routePath: "/lab/a", isLocalized: true, fragment: ""))
                == "/fr/lab/a"
        )
        #expect(
            frCtx.href(FragmentRoute(routePath: "/posts/p", isLocalized: false, fragment: nil))
                == "/posts/p"
        )

        // RoutePath.localePrefixAliases skips exact locale prefix and subpaths of that locale
        let exactEn = RoutePath.localePrefixAliases(for: "/en", locales: [.english, .french])
        #expect(exactEn.map(\.path) == ["/fr/en"])
        let subEn = RoutePath.localePrefixAliases(for: "/en/page", locales: [.english, .french])
        #expect(subEn.map(\.path) == ["/fr/en/page"])

        // Multi-level inheritParentAliases: non-immediate ancestor, root ancestor, empty segment, non-matching prefix, unlocalized alias
        let rootCrumb = NavigationCrumb(
            path: "/",
            basePath: "/",
            isLocalized: true,
            aliases: [RouteAlias("/home-legacy", localized: false)]
        )
        let docsCrumb = NavigationCrumb(
            path: "/docs",
            basePath: "/docs",
            isLocalized: true,
            aliases: [RouteAlias("/manual", localized: false)]
        )
        let deepCtx = RouteAliasContext(
            basePath: "/docs/guides/routing",
            path: "/docs/guides/routing",
            locale: .english,
            defaultLocale: .english,
            supportedLocales: [.english, .french],
            isLocalized: true,
            declaredAliases: [],
            ancestors: [rootCrumb, docsCrumb],
            relativeSegment: ""
        )
        let deepAliases = RouteAliasGenerator.inheritParentAliases.generate(deepCtx)
        #expect(deepAliases.contains(RouteAlias("/home-legacy/docs/guides/routing", localized: false)))
        #expect(deepAliases.contains(RouteAlias("/manual/guides/routing", localized: false)))
        #expect(deepAliases.allSatisfy { !$0.localized })

        let withSegmentCtx = RouteAliasContext(
            basePath: "/docs/guides/routing",
            path: "/docs/guides/routing",
            locale: .english,
            defaultLocale: .english,
            supportedLocales: [.english, .french],
            isLocalized: true,
            declaredAliases: [],
            ancestors: [docsCrumb, NavigationCrumb(path: "/docs/guides", basePath: "/docs/guides", aliases: ["/g"])],
            relativeSegment: "routing"
        )
        let withSegmentAliases = RouteAliasGenerator.inheritParentAliases.generate(withSegmentCtx)
        #expect(withSegmentAliases.contains(RouteAlias("/manual/guides/routing", localized: false)))
        #expect(!withSegmentAliases.contains(RouteAlias("/manual/routing", localized: false)))
        #expect(withSegmentAliases.contains(RouteAlias("/g/routing", localized: true)))

        let nonMatchingCtx = RouteAliasContext(
            basePath: "/unrelated/page",
            path: "/unrelated/page",
            locale: .english,
            defaultLocale: .english,
            supportedLocales: [.english, .french],
            isLocalized: true,
            declaredAliases: [],
            ancestors: [docsCrumb],
            relativeSegment: nil
        )
        #expect(RouteAliasGenerator.inheritParentAliases.generate(nonMatchingCtx).isEmpty)
    }
}
