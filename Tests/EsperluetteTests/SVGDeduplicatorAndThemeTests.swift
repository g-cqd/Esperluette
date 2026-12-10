import AemiCSS
import Esperluette
import EsperluetteHTML
import EsperluetteTheme
import Foundation
import Testing

@Page("/")
private struct ThemeEffectsDemoPage {
    var metadata: PageMetadata {
        PageMetadata(title: "Effects Demo", description: "Verifies SVG deduplication, progressive blur, and rail.")
    }

    var body: some View {
        SiteShell {
            HTMLPhrasing.a(href: "/") { "Effects" }
        } content: {
            HTMLFlow.h1 { "Effects" }
            HTMLFlow.p {
                "Read more on "
                HTMLPhrasing.a(href: "/") { "the home page" }
                "."
            }
            SiteScrollRail(label: .verbatim("Projects")) {
                HTMLListItems.li { HTMLFlow.span { "One" } }
                HTMLListItems.li { HTMLFlow.span { "Two" } }
            }
        }
    }
}

@Suite("SVG Deduplication, Progressive Blur, Hover Pills & Firefox Rail")
struct SVGDeduplicatorAndThemeTests {
    @Test("SVGDeduplicator hoists repeated SVGs and lifts/scopes inner <mask> defs")
    func deduplicatesRepeatedAndMaskedSVGs() {
        let star = #"<svg class="sym" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2L15 9H22Z"/></svg>"#
        let unique = #"<svg class="spark" viewBox="0 0 100 32" aria-hidden="true"><path d="M0 32L100 0Z"/></svg>"#
        let masked =
            ##"<svg class="sf" viewBox="0 0 279 236" aria-hidden="true"><defs><mask id="m1" x="0" y="0" width="279" height="236"><rect x="0" y="0" width="279" height="236" fill="#fff"/></mask></defs><g mask="url(#m1)"><path d="M0 0h10v10z"/></g></svg>"##

        let html = "<div>\(star) \(unique) \(star) \(masked) \(masked)</div>"
        let out = SVGDeduplicator.deduplicate(html)

        #expect(
            out.hasPrefix(#"<svg class="svg-sprite" width="0" height="0" aria-hidden="true" focusable="false"><defs>"#)
        )
        // Repeated icons collapsed to <use href="#es-...">
        #expect(out.components(separatedBy: "<use href=\"#es-").count == 5)  // 4 <use> callsites
        // Unique sparkline kept inline untouched
        #expect(out.contains(unique))
        // Inner <mask> lifted into top-level <defs> with scoped id and referenced via scoped url(#...)
        #expect(!out.contains(#"id="m1""#))
        #expect(out.contains(#"_m1""#))
        #expect(out.contains(#"_m1)"#))
        #expect(out.components(separatedBy: "<mask ").count == 2)  // defined once
    }

    @Test("SVGDeduplicator is a no-op when all SVGs are unique")
    func leavesUniqueSVGsUntouched() {
        let html = #"<svg viewBox="0 0 10 10"><path d="M0 0h10"/></svg><svg viewBox="0 0 20 20"><circle r="5"/></svg>"#
        #expect(SVGDeduplicator.deduplicate(html) == html)
    }

    @Test("SiteShell and SiteScrollRail emit sticky progressive blur, Firefox-safe rail, and clean CSS")
    func themeEffectsBuildCleanly() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-effects-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let route = RouteContext(
            siteHost: "effects.example",
            siteBaseURL: "https://effects.example",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/"]
        )
        let config = SiteBuildConfig(
            title: "Effects",
            summary: "Demo",
            siteHost: "effects.example",
            siteBaseURL: "https://effects.example",
            mode: .release,
            hosting: .cloudflarePages,
            styleSheet: ThemeStyleSheet.base
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(ThemeEffectsDemoPage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)

        let html = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(html.contains("data-pb=\"l1\""))
        #expect(!html.contains("data-pb=\"l2\""))
        #expect(!html.contains("rail-strip"))
        #expect(!html.contains("<script src="))
        let md = try String(contentsOf: tmp.appendingPathComponent("index.md"), encoding: .utf8)
        #expect(!md.contains("data-pb"))

        let cssText = CSSSerializer.serialize(ThemeStyleSheet.base.flattened())
        #expect(cssText.contains("overscroll-behavior-x:contain"))
        #expect(cssText.contains("scroll-snap-type:x proximity"))
        #expect(cssText.contains("prefers-reduced-transparency:reduce"))
        #expect(cssText.contains("prefers-reduced-motion:reduce"))
        #expect(cssText.contains("es-stroke-out"))
        #expect(cssText.contains("animation-timeline: scroll()"))
        #expect(cssText.contains("contain:layout paint style"))
        #expect(!cssText.contains("data-sticky"))
        #expect(cssText.contains("blur(2.5px)"))
        #expect(cssText.contains("blur(1.5px)"))
    }

    @Test("LocaleFlag vectors optimize cleanly and SiteBrandLink + SiteLocaleSwitcher render B3/L7 markup")
    func localeFlagsAndBackNav() {
        let uk = LocaleFlag.unitedKingdom.optimizedSVG(preset: .tight)
        let frNavy = LocaleFlag.franceNavy.optimizedSVG(preset: .tight)
        let frDSFR = LocaleFlag.franceDSFR.optimizedSVG(preset: .tight)

        #expect(uk.contains("#012169"))
        #expect(uk.contains("#c8102e"))
        #expect(frNavy.contains("#002654"))
        #expect(frNavy.contains("#ce1126"))
        #expect(frDSFR.contains("#000091"))
        #expect(frDSFR.contains("#e1000f"))
        #expect(LocaleFlag.france == .franceNavy)

        let switcher = SiteLocaleSwitcher.englishFrench(
            currentLocale: .english,
            currentPath: "/projects",
            alternatePath: "/fr/projects"
        )
        let route = RouteContext(
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            path: "/projects",
            locale: .english,
            alternateLocales: [.english: "/projects", .french: "/fr/projects"]
        )
        let scope = RenderScope(environment: EnvironmentValues(), route: route, mode: .debug)
        var session = RenderSession()
        ViewRenderer.render(switcher, into: &session, scope: scope)
        let html = session.html.string
        #expect(html.contains("aria-current=\"true\""))
        #expect(html.contains("English"))
        #expect(html.contains("Français"))
        #expect(html.contains("href=\"/fr/projects\""))
        #expect(html.contains("hreflang=\"fr\""))
        #expect(html.contains("#002654"))
        #expect(html.contains("#012169"))

        let brand = SiteBrandLink(homePath: "/", mode: .chevronBack) { "Demo Brand" }
        var subSession = RenderSession()
        ViewRenderer.render(brand, into: &subSession, scope: scope)
        #expect(subSession.html.string.contains("Back"))
        #expect(!subSession.html.string.contains("Demo Brand"))

        let homeRoute = RouteContext(
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/", .french: "/fr/"]
        )
        var homeSession = RenderSession()
        ViewRenderer.render(
            brand,
            into: &homeSession,
            scope: RenderScope(environment: EnvironmentValues(), route: homeRoute, mode: .debug)
        )
        #expect(homeSession.html.string.contains("Demo Brand"))
        #expect(!homeSession.html.string.contains("Back"))
    }
}
