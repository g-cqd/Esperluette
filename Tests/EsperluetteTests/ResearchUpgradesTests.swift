import AemiHTML
import Esperluette
import EsperluetteAssets
import EsperluetteCore
import EsperluetteHTML
import EsperluettePublish
import EsperluetteSVG
import Foundation
import Testing

@Suite("Research-Driven Safety, Security, Geometry, Compression & Search Upgrades")
struct ResearchUpgradesTests {
    @Test("Zero-alloc SIMD HTMLWriter handles multi-KB text & attribute chunks cleanly")
    func htmlWriterStackChunkedSIMD() {
        var writer = HTMLWriter(capacity: 8192)
        let big = String(repeating: "abcdef0123456789 ", count: 250) + "<script>&\"'ok"
        writer.appendEscapedText(big)
        let out = writer.string
        #expect(out.hasSuffix("&lt;script&gt;&amp;\"'ok"))
        #expect(out.utf8.count > 4000)

        var attrWriter = HTMLWriter(capacity: 512)
        attrWriter.appendEscapedAttribute("a&b<c>d\"e'f")
        #expect(attrWriter.string == "a&amp;b&lt;c&gt;d&quot;e&#39;f")
    }

    @Test("RawHTML.sanitized strips mXSS SVG/MathML, scripts, and event handlers")
    func rawHTMLSanitized() {
        let dirty =
            "<p onclick=\"alert(1)\">Hello <svg><desc><img src=x onerror=alert(1)></desc></svg><a href=\"javascript:evil()\">bad</a></p>"
        let safe = RawHTML.sanitized(dirty)
        #expect(!safe.html.lowercased().contains("onclick"))
        #expect(!safe.html.lowercased().contains("onerror"))
        #expect(!safe.html.lowercased().contains("<svg"))
        #expect(!safe.html.lowercased().contains("javascript:"))
        #expect(safe.html.contains("Hello"))
    }

    @Test("SiteScriptEmitter escapes HTML5 §13.2.5.17 <!--, <script, and </script")
    func scriptEmitterEscapesDoubleEscapedState() {
        let resolved = SiteScriptEmitter.resolve([
            .inline("const x = \"<!-- <SCRIPT>x</ScRiPt>\";")
        ])
        let html = resolved.scriptTagsHTML
        #expect(!html.lowercased().contains("<!--"))
        #expect(!html.lowercased().contains("<script>x"))
        #expect(!html.lowercased().contains("</script>\""))
        #expect(resolved.inlineScriptHashes.count == 1)
    }

    @Test("CloudflareArtifacts scopes per-route style-src hashes and CORP: cross-origin on feeds/discovery")
    func perRouteStyleCSPAndCORP() {
        let cfg = CloudflareHeadersConfig(
            styleHashes: [],
            scriptHashes: [],
            allowSelfScripts: false,
            routeScriptCSPs: [
                RouteScriptCSP(path: "/a", styleHashes: ["'sha256-AAA='"]),
                RouteScriptCSP(path: "/b", allowSelfScripts: true, styleHashes: ["'sha256-BBB='"])
            ],
            allowAPICatalogLink: true
        )
        let headers = CloudflareArtifacts.renderHeaders(cfg)
        // Global CSP must stay constant size without per-page style hashes.
        let globalCSP = CloudflareArtifacts.cspHeaderValue(
            styleHashes: cfg.styleHashes,
            scriptHashes: cfg.scriptHashes,
            allowSelfScripts: cfg.allowSelfScripts
        )
        #expect(!globalCSP.contains("sha256-AAA="))
        #expect(!globalCSP.contains("sha256-BBB="))

        let routeCSPs = CloudflareArtifacts.routeCSPValues(cfg)
        #expect(routeCSPs["/a"]?.contains("'sha256-AAA='") == true)
        #expect(routeCSPs["/b"]?.contains("'sha256-BBB='") == true)
        #expect(routeCSPs["/b"]?.contains("script-src 'self'") == true)

        // Public syndication & discovery files receive CORP: cross-origin.
        #expect(
            headers.contains(
                "/feed.xml\n  Access-Control-Allow-Origin: *\n  Cross-Origin-Resource-Policy: cross-origin"
            )
        )
        #expect(
            headers.contains(
                "/llms.txt\n  Access-Control-Allow-Origin: *\n  Cross-Origin-Resource-Policy: cross-origin"
            )
        )
    }

    @Test("Cloudflare worker template enforces MCP Origin, body cap, and batch size cap")
    func cloudflareWorkerHardening() throws {
        let js = try CloudflareWorkerArtifact.renderWorkerJS(
            siteHost: "example.com",
            agentConfig: AgentDiscoveryConfig(),
            headersConfig: CloudflareHeadersConfig(),
            redirects: []
        )
        #expect(js.contains("MAX_MCP_BODY_BYTES"))
        #expect(js.contains("MAX_MCP_BATCH_SIZE"))
        #expect(js.contains("isAllowedMCPOrigin"))
        #expect(js.contains("Forbidden Origin"))
    }

    @Test("Precompressor trains RFC 9842 Zstd dictionary and frames dcz strictly smaller than raw")
    func precompressorRFC9842Dictionary() {
        var samples: [[UInt8]] = []
        for i in 0 ..< 12 {
            let page =
                "<!doctype html><html lang=\"en\"><head><title>Article \(i)</title><link rel=\"stylesheet\" href=\"/assets/s.abc.css\"></head>"
                + "<body><header><nav><a href=\"/\">Home</a><a href=\"/docs\">Docs</a><a href=\"/about\">About</a></nav></header>"
                + "<main><h1>Article \(i)</h1><p>Shared documentation shell with unique body paragraph number \(i) discussing Esperluette and AemiCSS optimization.</p></main>"
                + "<footer>Copyright 2026 Esperluette Static Site Generator</footer></body></html>"
            samples.append(Array(page.utf8))
        }
        let dict = Precompressor.trainSiteDictionary(samples: samples, capacity: 4096)
        #expect(dict != nil)
        if let dict {
            #expect(dict.sha256.count == 32)
            #expect(dict.useAsDictionaryHeader.contains("match=\"/*\""))
            let dcz = Precompressor.compressDCZ(samples[0], using: dict)
            #expect(dcz != nil)
            if let dcz {
                #expect(dcz.count < samples[0].count)
            }
        }
    }

    @Test("FontPipeline.FallbackMetrics parses synthetic SFNT head+hhea tables for 0.000 CLS overrides")
    func fontFallbackMetricsSFNT() {
        // Minimal valid SFNT header (2 tables: head @ 44, hhea @ 80)
        var bytes = [UInt8](repeating: 0, count: 120)
        // numTables = 2
        bytes[4] = 0
        bytes[5] = 2
        // Table 0: "head" offset = 44, length = 36
        for (i, b) in "head".utf8.enumerated() { bytes[12 + i] = b }
        bytes[12 + 11] = 44
        // Table 1: "hhea" offset = 80, length = 36
        for (i, b) in "hhea".utf8.enumerated() { bytes[28 + i] = b }
        bytes[28 + 11] = 80
        // head.unitsPerEm (at offset 44 + 18 = 62) = 1000 (0x03E8)
        bytes[62] = 0x03
        bytes[63] = 0xE8
        // hhea.ascent (at offset 80 + 4 = 84) = 900 (0x0384)
        bytes[84] = 0x03
        bytes[85] = 0x84
        // hhea.descent (at offset 80 + 6 = 86) = -200 (0xFF38)
        bytes[86] = 0xFF
        bytes[87] = 0x38
        // hhea.lineGap (at offset 80 + 8 = 88) = 50 (0x0032)
        bytes[88] = 0x00
        bytes[89] = 0x32

        let metrics = FontPipeline.FallbackMetrics.parseSFNT(bytes)
        #expect(metrics != nil)
        if let metrics {
            #expect(abs(metrics.ascentOverridePercent - 90.0) < 0.01)
            #expect(abs(metrics.descentOverridePercent - 20.0) < 0.01)
            #expect(abs(metrics.lineGapOverridePercent - 5.0) < 0.01)
            let css = metrics.fallbackFontFaceCSS(aliasFamily: "Inter Fallback")
            #expect(css.contains("ascent-override:90%"))
            #expect(css.contains("descent-override:20%"))
            #expect(css.contains("line-gap-override:5%"))
        }
    }

    @Test(
        "SVG Chan-Chin O(n^2) visibility-cone DP simplifies 512-vertex polyline exactly, and SVGTransformBaker bakes translate"
    )
    func svgGeometryAndXMLTransformBaking() {
        // 512 collinear points with tiny < 0.05 noise collapse to exact 2 endpoints (n > 256!).
        let n = 512
        var xs: [Double] = []
        var ys: [Double] = []
        for i in 0 ..< n {
            let t = Double(i)
            xs.append(t)
            ys.append(0.02 * sin(t * 0.5))
        }
        let kept = SVGPathCombinatorics.keptIndicesExactDP(xs: xs, ys: ys, tolerance: 0.1)
        #expect(kept == [0, n - 1])

        // Continuous point-to-segment Hausdorff recognizes subdivided vs unsubdivided segment as 0 error.
        let orig: [SVGCanonSegment] = [
            .moveTo(.init(x: 0, y: 0)), .lineTo(.init(x: 50, y: 0)), .lineTo(.init(x: 100, y: 0))
        ]
        let cand: [SVGCanonSegment] = [.moveTo(.init(x: 0, y: 0)), .lineTo(.init(x: 100, y: 0))]
        let err = SVGErrorVerifier.continuousPointToSegmentHausdorff(original: orig, candidate: cand)
        #expect(err < 1e-9)

        // AemiXML-backed transform baking removes `<g transform="translate(10,20)">` and folds coordinates.
        let svg = "<svg viewBox=\"0 0 100 100\"><g transform=\"translate(10,20)\"><path d=\"M0 0L10 10\"/></g></svg>"
        let res = SVGOptimizer.optimizeDocument(svg)
        #expect(!res.output.contains("<g"))
        #expect(!res.output.contains("translate("))
        #expect(res.output.utf8.count < svg.utf8.count)
    }

    @Test("Differential test: esp_svg_directed_p2s_sq SIMD matches scalar across boundary segment counts & early exit")
    func svgPointToSegmentSIMDDifferential() {
        var state: UInt64 = 0x5767_D1FF_2026
        func nextDouble() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((state >> 11) & 0x1F_FFFF) / Double(0x1F_FFFF) * 100.0 - 50.0
        }

        for ns in [1, 2, 3, 4, 5, 7, 8, 15, 16, 31, 64, 127, 200] {
            var sx: [Double] = []
            var sy: [Double] = []
            var dx: [Double] = []
            var dy: [Double] = []
            var inv: [Double] = []
            for j in 0 ..< ns {
                let x0 = nextDouble()
                let y0 = nextDouble()
                // Include deliberate zero-length degenerate segments every 11th index.
                let ddx = (j % 11 == 0) ? 0.0 : nextDouble() * 0.25
                let ddy = (j % 11 == 0) ? 0.0 : nextDouble() * 0.25
                let len2 = ddx * ddx + ddy * ddy
                sx.append(x0)
                sy.append(y0)
                dx.append(ddx)
                dy.append(ddy)
                inv.append(len2 > 1e-24 ? (1.0 / len2) : 0.0)
            }
            let nq = 37
            let qx = (0 ..< nq).map { _ in nextDouble() }
            let qy = (0 ..< nq).map { _ in nextDouble() }

            let simdFull = SVGKernelDispatch.directedPointToSegmentsSquared(
                queryXs: qx,
                queryYs: qy,
                segStartXs: sx,
                segStartYs: sy,
                segDXs: dx,
                segDYs: dy,
                segInvLenSq: inv,
                earlyExitSquared: .infinity,
                backend: .simd
            )
            let scalFull = SVGKernelDispatch.directedPointToSegmentsSquared(
                queryXs: qx,
                queryYs: qy,
                segStartXs: sx,
                segStartYs: sy,
                segDXs: dx,
                segDYs: dy,
                segInvLenSq: inv,
                earlyExitSquared: .infinity,
                backend: .scalar
            )
            #expect(abs(simdFull - scalFull) <= max(1e-9, scalFull * 1e-12))

            // Verify early-exit parity with tight threshold.
            let bound = simdFull * 0.5
            let simdEarly = SVGKernelDispatch.directedPointToSegmentsSquared(
                queryXs: qx,
                queryYs: qy,
                segStartXs: sx,
                segStartYs: sy,
                segDXs: dx,
                segDYs: dy,
                segInvLenSq: inv,
                earlyExitSquared: bound,
                backend: .simd
            )
            let scalEarly = SVGKernelDispatch.directedPointToSegmentsSquared(
                queryXs: qx,
                queryYs: qy,
                segStartXs: sx,
                segStartYs: sy,
                segDXs: dx,
                segDYs: dy,
                segInvLenSq: inv,
                earlyExitSquared: bound,
                backend: .scalar
            )
            #expect((simdEarly > bound) == (scalEarly > bound))
            #expect(abs(simdEarly - scalEarly) <= max(1e-9, scalEarly * 1e-12))
        }
    }

    @Test("Differential test: algebraic Chan-Chin visibility cone matches brute-force exact Imai-Iri DP")
    func algebraicChanChinMatchesBruteForceExact() {
        var state: UInt64 = 0xC4A7_C417_2026
        func nextUnit() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((state >> 11) & 0xFFFF) / Double(0xFFFF)
        }

        for _ in 0 ..< 25 {
            let n = 40
            var xs: [Double] = [0]
            var ys: [Double] = [0]
            var angle = nextUnit() * 2.0 * .pi
            for _ in 1 ..< n {
                angle += (nextUnit() - 0.5) * 0.7
                let step = 0.5 + nextUnit() * 3.0
                xs.append(xs.last! + cos(angle) * step)
                ys.append(ys.last! + sin(angle) * step)
            }
            let tol = 0.45

            let fast = SVGPathCombinatorics.keptIndicesExactDP(xs: xs, ys: ys, tolerance: tol)
            let exactMinEdges = bruteForceExactImaiIriEdges(xs: xs, ys: ys, tolerance: tol)
            #expect(fast.count - 1 == exactMinEdges)
        }
    }

    /// Independent scalar reference oracle for exact minimum-vertex local-Fréchet Imai–Iri DP.
    private func bruteForceExactImaiIriEdges(xs: [Double], ys: [Double], tolerance: Double) -> Int {
        let count = xs.count
        let tolSq = tolerance * tolerance
        var edges = [Int](repeating: count, count: count)
        edges[0] = 0
        for from in 0 ..< (count - 1) {
            edges[from + 1] = min(edges[from + 1], edges[from] + 1)
            for to in stride(from: from + 2, to: count, by: 1)
            where isValidLocalFrechetShortcut(xs: xs, ys: ys, from: from, to: to, tolSq: tolSq) {
                edges[to] = min(edges[to], edges[from] + 1)
            }
        }
        return edges[count - 1]
    }

    private func isValidLocalFrechetShortcut(xs: [Double], ys: [Double], from: Int, to: Int, tolSq: Double) -> Bool {
        let ax = xs[from]
        let ay = ys[from]
        let dx = xs[to] - ax
        let dy = ys[to] - ay
        let len2 = dx * dx + dy * dy
        var prevProj = -Double.infinity
        for k in (from + 1) ..< to {
            let vx = xs[k] - ax
            let vy = ys[k] - ay
            if len2 <= 1e-24 {
                if vx * vx + vy * vy > tolSq { return false }
                continue
            }
            let rawT = (vx * dx + vy * dy) / len2
            if rawT < prevProj - 1e-9 { return false }
            prevProj = rawT
            let t = min(1.0, max(0.0, rawT))
            let ex = vx - t * dx
            let ey = vy - t * dy
            if ex * ex + ey * ey > tolSq { return false }
        }
        return true
    }

    @Test("SearchIndexGenerator exports AemiSearch BM25F prefix-sharded static index")
    func bm25fShardedSearchExport() throws {
        let items = [
            ContentEntry(
                slug: "cascade",
                path: "/docs/cascade",
                header: ContentEntry.Header(
                    title: "CSS Cascade Optimization",
                    summary: "Formal graph closure",
                    tags: ["css", "cascade"]
                ),
                bodyMarkdown: "Picard minimum-weight closure guarantees cascade preservation.",
                readingMinutes: 2
            ),
            ContentEntry(
                slug: "intro",
                path: "/docs/intro",
                header: ContentEntry.Header(
                    title: "Getting Started",
                    summary: "Overview",
                    tags: ["guide"]
                ),
                bodyMarkdown: "Esperluette uses AemiCSS for cascade optimization.",
                readingMinutes: 1
            )
        ]
        let files = try SearchIndexGenerator.encodeBM25FShards(entries: items, prefixLength: 2)
        #expect(files["manifest.json"] != nil)
        #expect(files["shards/ca.json"] != nil)
        let manifestText = String(decoding: files["manifest.json"] ?? [], as: UTF8.self)
        #expect(manifestText.contains("\"algorithm\":\"bm25f\""))
        let caShard = String(decoding: files["shards/ca.json"] ?? [], as: UTF8.self)
        #expect(caShard.contains("\"cascade\":[[0,"))
    }
}
