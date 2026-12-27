import AemiCSS
import Esperluette
import EsperluetteAssets
import EsperluetteCore
import EsperluetteHTML
import EsperluettePublish
import EsperluetteSVG
import EsperluetteTheme
import Foundation
import Testing

@Page("/explicit", localized: false, section: "misc")
private struct ExplicitConformancePage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: "Explicit", description: "Explicit Page conformance with @Page macro.")
    }

    var body: some View {
        let heading = "Explicit Page"
        main {
            h1(heading)
            p("Compiles cleanly with zero redundant conformance warnings.")
        }
    }
}

@Page(error: .notFound)
private struct Scoped404Page: Page {
    var metadata: PageMetadata {
        PageMetadata(
            title: "404 · Not Found",
            description: "Page not found.",
            scripts: [
                .external(path: "easter-egg.js", content: "console.log('404');"),
                .inline("window.__ok = '</script>';")
            ]
        )
    }

    var body: some View {
        main {
            h1("404")
            p("Not found.")
        }
    }
}

private struct SVGHomePage: Page {
    static let routePath = "/"

    var metadata: PageMetadata {
        PageMetadata(title: "Home", description: "Zero-JS home page with inline SVG.")
    }

    var body: some View {
        main {
            h1("Home")
            RawHTML(
                """
                <svg viewBox="0 0 100 100" width="24" height="24" aria-hidden="true">\
                <path d="M 10.0000 10.0000 L 90.0000 10.0000 L 90.0000 90.0000 L 10.0000 90.0000 Z"/></svg>
                """,
                markdownFallback: ""
            )
        }
    }
}

@Suite("Esperluette 0.4.0 · Scoped SiteScript CSP, Persistent Cache, Dev Classifier & ImagePipeline")
struct V040CapabilitiesTests {
    @Test("Per-route SiteScript keeps global script-src 'none' and scopes _headers + _worker.js to /404.html")
    func scopedSiteScriptCSPAndSRI() throws {
        let fm = FileManager.default
        let outDir = fm.temporaryDirectory.appendingPathComponent("esperluette-v040-script-\(UUID().uuidString)")
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outDir) }

        let homeRoute = RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/")
        let errRoute = RouteContext(
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            path: Scoped404Page.routePath
        )
        let explicitRoute = RouteContext(
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            path: ExplicitConformancePage.routePath
        )

        var agent = AgentDiscoveryConfig()
        agent.enabled = true
        agent.emitCloudflareWorker = true

        let config = SiteBuildConfig(
            title: "Scoped Scripts Test",
            summary: "Verifies route-scoped CSP and SRI.",
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            styleSheet: ThemeStyleSheet.base,
            agentDiscovery: agent,
            emitSpeculationRules: false
        )

        let report = try SiteBuilder.build(
            pages: [
                SitePageEntry(SVGHomePage(), route: homeRoute),
                SitePageEntry(ExplicitConformancePage(), route: explicitRoute, section: "misc"),
                SitePageEntry(Scoped404Page(), route: errRoute, section: "error")
            ],
            config: config,
            outputDirectory: outDir.path
        )

        #expect(report.auditFindings.isEmpty)

        let headers = try String(contentsOf: outDir.appendingPathComponent("_headers"), encoding: .utf8)
        let globalSection = headers.components(separatedBy: "\n\n").first ?? ""
        #expect(globalSection.contains("script-src 'none'"))
        #expect(headers.contains("\n/404.html\n  ! Content-Security-Policy\n  Content-Security-Policy:"))
        #expect(headers.contains("script-src 'self' 'sha256-"))

        let errHTML = try String(contentsOf: outDir.appendingPathComponent("404.html"), encoding: .utf8)
        #expect(errHTML.contains("src=\"/assets/js/easter-egg."))
        #expect(errHTML.contains("integrity=\"sha256-"))
        #expect(!errHTML.contains("crossorigin=\"anonymous\""))
        #expect(errHTML.contains("\\u003C\\/script>"))
        #expect(!errHTML.contains("</script>'"))
        #expect(!errHTML.contains("</script>';</script>"))

        let homeHTML = try String(contentsOf: outDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(!homeHTML.contains("easter-egg"))

        let worker = try String(contentsOf: outDir.appendingPathComponent("_worker.js"), encoding: .utf8)
        #expect(worker.contains("const ROUTE_CSPS = "))
        #expect(worker.contains("\"/404.html\""))
        #expect(worker.contains("status === 404"))
    }

    @Test("PersistentBuildCache reuses optimized SVGs across builds with zero misses on second build")
    func persistentBuildCacheAcrossBuilds() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("esperluette-v040-cache-\(UUID().uuidString)")
        let cacheDir = root.appendingPathComponent("cache")
        let out1 = root.appendingPathComponent("dist1")
        let out2 = root.appendingPathComponent("dist2")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let route = RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/")
        let config = SiteBuildConfig(
            title: "Cache Test",
            summary: "Verifies persistent SVG cache.",
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            styleSheet: ThemeStyleSheet.base,
            features: SiteFeatures(optimizeSVGs: true, svgPreset: .tight),
            cacheDirectory: cacheDir.path
        )

        let first = try SiteBuilder.build(
            pages: [SitePageEntry(SVGHomePage(), route: route)],
            config: config,
            outputDirectory: out1.path
        )
        #expect(first.cacheStats.misses >= 1)

        let second = try SiteBuilder.build(
            pages: [SitePageEntry(SVGHomePage(), route: route)],
            config: config,
            outputDirectory: out2.path
        )
        #expect(second.cacheStats.misses == 0)
        #expect(second.cacheStats.hits >= 1)

        let html1 = try String(contentsOf: out1.appendingPathComponent("index.html"), encoding: .utf8)
        let html2 = try String(contentsOf: out2.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(html1 == html2)
    }

    @Test("DevWatchClassifier separates content-only edits from Swift/catalog rebuilds")
    func devWatchClassifier() {
        let base: [String: Double] = [
            "Sources/Site/Site.swift": 100.0,
            "Sources/Site/Resources/Localizable.xcstrings": 100.0,
            "Package.swift": 100.0,
            "content/hello.md": 100.0,
            "assets/hero.png": 100.0
        ]
        #expect(DevWatchClassifier.classify(previous: base, current: base) == .none)

        var contentEdit = base
        contentEdit["content/hello.md"] = 200.0
        #expect(DevWatchClassifier.classify(previous: base, current: contentEdit) == .contentOnly)

        var assetAdded = base
        assetAdded["data/projects.json"] = 200.0
        #expect(DevWatchClassifier.classify(previous: base, current: assetAdded) == .contentOnly)

        var swiftEdit = base
        swiftEdit["Sources/Site/Site.swift"] = 200.0
        #expect(DevWatchClassifier.classify(previous: base, current: swiftEdit) == .swiftSources)

        var catalogEdit = base
        catalogEdit["Sources/Site/Resources/Localizable.xcstrings"] = 200.0
        #expect(DevWatchClassifier.classify(previous: base, current: catalogEdit) == .swiftSources)

        var manifestEdit = base
        manifestEdit["Package.swift"] = 200.0
        #expect(DevWatchClassifier.classify(previous: base, current: manifestEdit) == .swiftSources)
    }

    @Test("ImageLQIPExtractor and ImagePipeline extract palettes from pixel grids, PNGs, and SVGs")
    func imageLQIPAndPipeline() throws {
        // 1. Direct pixel grid: top-left coral (#e04020), bottom-right navy (#102050).
        let w = 4
        let h = 4
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0 ..< h {
            for x in 0 ..< w {
                let idx = (y * w + x) * 4
                if x < 2 && y < 2 {
                    rgba[idx] = 0xE0
                    rgba[idx + 1] = 0x40
                    rgba[idx + 2] = 0x20
                    rgba[idx + 3] = 0xFF
                } else {
                    rgba[idx] = 0x10
                    rgba[idx + 1] = 0x20
                    rgba[idx + 2] = 0x50
                    rgba[idx + 3] = 0xFF
                }
            }
        }
        let grid = try #require(ImagePixelGrid(width: w, height: h, rgba: rgba))
        let gridPalette = ImageLQIPExtractor.extractPalette(from: grid)
        #expect(gridPalette.base.hasPrefix("#") && gridPalette.base.count == 7)
        #expect(gridPalette.primary != gridPalette.secondary)

        // 2. Real PNG file on disk (valid zlib IDAT) -> cross-platform pure-Swift PNG decoder + ImagePipeline.
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("esperluette-v040-img-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        let pngURL = tmp.appendingPathComponent("sample.png")
        try Data(makeMinimalRGBPNG(width: 4, height: 4)).write(to: pngURL)

        let pngPalette = try #require(ImageLQIPExtractor.extractPalette(atPath: pngURL.path))
        #expect(pngPalette.base.hasPrefix("#"))

        let outDir = tmp.appendingPathComponent("dist")
        let cacheDir = tmp.appendingPathComponent("img-cache")
        let processed = try ImagePipeline.process(
            sourcePath: pngURL.path,
            publicPrefix: "assets/img",
            outputDirectory: outDir.path,
            options: ImagePipelineOptions(widths: [4, 640], formats: [.webp], cacheDirectory: cacheDir.path)
        )
        #expect(processed.width == 4)
        #expect(processed.height == 4)
        #expect(processed.fallbackSrc.hasPrefix("/assets/img/sample."))
        #expect(processed.palette == pngPalette)

        let view = processed.responsiveImage(alt: "Sample image", sizes: "100vw")
        let scope = RenderScope(
            route: RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/")
        )
        var session = RenderSession()
        ViewRenderer.render(view, into: &session, scope: scope)
        let html = session.html.string
        #expect(html.contains("<picture"))
        #expect(html.contains("feGaussianBlur"))
        #expect(html.contains(processed.fallbackSrc))

        // 3. SVG auto-LQIP extraction.
        let svgURL = tmp.appendingPathComponent("hero.svg")
        try Data(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 64 32\"><rect fill=\"#141413\"/><circle fill=\"#0066cc\"/><path fill=\"#f5f4f0\"/></svg>"
                .utf8
        )
        .write(to: svgURL)
        let svgLQIP = try #require(LQIPPlaceholder.fromImage(atPath: svgURL.path))
        #expect(svgLQIP.svgMarkup.contains("#141413"))
        #expect(svgLQIP.svgMarkup.contains("#0066cc"))
        #expect(svgLQIP.svgMarkup.contains("#f5f4f0"))
    }
}

/// Constructs a valid 8-bit RGB PNG with an RFC 1950 zlib-wrapped stored DEFLATE block (no external deps).
private func makeMinimalRGBPNG(width: Int, height: Int) -> [UInt8] {
    var raw: [UInt8] = []
    for y in 0 ..< height {
        raw.append(0)  // filter = None
        for x in 0 ..< width {
            if x < width / 2 && y < height / 2 {
                raw.append(contentsOf: [0xD0, 0x30, 0x20])
            } else {
                raw.append(contentsOf: [0x15, 0x35, 0x70])
            }
        }
    }
    let zlib = wrapStoredZlib(raw)

    var ihdr: [UInt8] = []
    appendUInt32BE(UInt32(width), to: &ihdr)
    appendUInt32BE(UInt32(height), to: &ihdr)
    ihdr.append(contentsOf: [8, 2, 0, 0, 0])  // 8-bit RGB, deflate, standard filter, non-interlaced

    var out: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    appendPNGChunk(type: "IHDR", data: ihdr, to: &out)
    appendPNGChunk(type: "IDAT", data: zlib, to: &out)
    appendPNGChunk(type: "IEND", data: [], to: &out)
    return out
}

private func wrapStoredZlib(_ payload: [UInt8]) -> [UInt8] {
    var out: [UInt8] = [0x78, 0x01]  // CMF=deflate 32K, FLG=no dict, check bits valid (0x7801 % 31 == 0)
    out.append(0x01)  // BFINAL=1, BTYPE=00 (stored)
    let len = UInt16(payload.count)
    let nlen = ~len
    out.append(UInt8(len & 0xFF))
    out.append(UInt8(len >> 8))
    out.append(UInt8(nlen & 0xFF))
    out.append(UInt8(nlen >> 8))
    out.append(contentsOf: payload)
    // Adler-32
    var s1: UInt32 = 1
    var s2: UInt32 = 0
    for byte in payload {
        s1 = (s1 + UInt32(byte)) % 65_521
        s2 = (s2 + s1) % 65_521
    }
    appendUInt32BE((s2 << 16) | s1, to: &out)
    return out
}

private func appendPNGChunk(type: String, data: [UInt8], to out: inout [UInt8]) {
    appendUInt32BE(UInt32(data.count), to: &out)
    let typeBytes = Array(type.utf8)
    out.append(contentsOf: typeBytes)
    out.append(contentsOf: data)
    let crc = crc32(typeBytes + data)
    appendUInt32BE(crc, to: &out)
}

private func appendUInt32BE(_ value: UInt32, to out: inout [UInt8]) {
    out.append(UInt8((value >> 24) & 0xFF))
    out.append(UInt8((value >> 16) & 0xFF))
    out.append(UInt8((value >> 8) & 0xFF))
    out.append(UInt8(value & 0xFF))
}

private func crc32(_ bytes: [UInt8]) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in bytes {
        crc ^= UInt32(byte)
        for _ in 0 ..< 8 {
            crc = (crc & 1) != 0 ? (0xEDB8_8320 ^ (crc >> 1)) : (crc >> 1)
        }
    }
    return crc ^ 0xFFFF_FFFF
}
