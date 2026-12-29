import AemiCSS
import AemiCSSOptimizer
import AmpersandCore
import EsperluetteCore
import EsperluetteHTML
import EsperluettePublish
import Foundation
import Testing

@Suite("Ampersand · Static SiteBuilder @Page Bridge")
struct SiteBuilderAmpersandBridgeTests {
    private static let wonClass = CSSClass("tq-status-won")
    private static let tileClass = CSSClass("tq-tile")

    private struct ReactiveGamePage: Page {
        static let routePath = "/"
        var metadata: PageMetadata {
            PageMetadata(title: "Taquin Live", description: "Reactive static page with automatic Ampersand bridge.")
        }
        var body: some View {
            let moves = Signal("moves", initial: 0)
            let isWon = Signal("isWon", initial: false)
            main {
                h1("Taquin")
                LiveToggle(when: isWon, toggle: SiteBuilderAmpersandBridgeTests.wonClass, id: "status-box") {
                    LiveText(moves, id: "moves-count")
                }
            }
        }
    }

    private struct StaticAboutPage: Page {
        static let routePath = "/about"
        var metadata: PageMetadata {
            PageMetadata(title: "About", description: "Pure zero-JS static page.")
        }
        var body: some View {
            main {
                h1("About")
                p("Static page with zero JS.")
            }
        }
    }

    @Test("SiteBuilder auto-collects LiveIR from @Page, preserves dynamic CSS classes, and scopes Ampersand JS + CSP")
    func siteBuilderAutoBridgesAmpersandPage() throws {
        let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("esperluette-amp-bridge-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let sheet = StyleSheet {
            Rule(Self.wonClass) { color(.hex("#16a34a")) }
            Rule(Self.tileClass) { aspectRatio(1, 1) }
        }
        let config = SiteBuildConfig(
            title: "Bridge Test",
            summary: "Verifies automatic @Page <-> Ampersand bridge.",
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            mode: .release,
            styleSheet: sheet,
            cssOptimization: CSSOptimizationOptions(
                pruneUnusedRules: true,
                bundling: .inlineOnly,
                compactClasses: true,
                preservedClasses: [Self.tileClass.name]
            )
        )
        let pages = [
            SitePageEntry(
                ReactiveGamePage(),
                route: RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/")
            ),
            SitePageEntry(
                StaticAboutPage(),
                route: RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/about")
            )
        ]
        let report = try SiteBuilder.build(pages: pages, config: config, outputDirectory: tmpDir.path)
        let errors = report.auditFindings.filter { $0.severity == .error }
        #expect(errors.isEmpty, "Unexpected audit errors: \(errors)")

        let homeHTML = try String(contentsOf: tmpDir.appendingPathComponent("index.html"), encoding: .utf8)
        let aboutHTML = try String(contentsOf: tmpDir.appendingPathComponent("about/index.html"), encoding: .utf8)
        // Dynamic class from LiveToggle AND explicitly preserved tileClass both survived Pass 1 + Pass 3!
        #expect(homeHTML.contains(".tq-status-won{"))
        #expect(homeHTML.contains(".tq-tile{"))
        // Auto-compiled Ampersand ES module injected ONLY on the reactive page, NOT on /about!
        #expect(homeHTML.contains(#"<script type="module" src="/assets/amp."#))
        #expect(!aboutHTML.contains(#"/assets/amp."#))

        // Verify the emitted JS bundle exists and calls boot().
        let ampAsset = report.emittedFiles.first { $0.hasPrefix("assets/amp.") && $0.hasSuffix(".js") }
        #expect(ampAsset != nil)
        if let ampAsset {
            let js = try String(contentsOf: tmpDir.appendingPathComponent(ampAsset), encoding: .utf8)
            #expect(js.contains("globalThis.__amp = boot();"))
            #expect(js.contains("tq-status-won"))
        }

        // Verify global `/*` CSP has NO `script-src 'self'`, while `/` + `_worker.js` scope it strictly to "/".
        let headers = try String(contentsOf: tmpDir.appendingPathComponent("_headers"), encoding: .utf8)
        let worker = try String(contentsOf: tmpDir.appendingPathComponent("_worker.js"), encoding: .utf8)
        let globalSection = headers.components(separatedBy: "\n\n").first ?? ""
        #expect(!globalSection.contains("script-src 'self'"))
        #expect(headers.contains("script-src 'self'"))
        #expect(worker.contains("script-src 'self'"))
    }
}
