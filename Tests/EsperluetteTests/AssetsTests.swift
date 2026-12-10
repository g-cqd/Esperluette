import Esperluette
import Testing

private struct StubFontRunner: FontSubsetRunner {
    func subset(
        sourcePath: String,
        unicodeRanges: String,
        pinnedAxes: [String: Double]
    ) async throws(FontSubsetError) -> [UInt8] {
        Array("WOFF2:\(sourcePath):\(unicodeRanges.count):\(pinnedAxes.count)".utf8)
    }
}

@Suite("Stage 3a · SIMD Kernels & Assets Pipeline")
struct AssetsTests {
    @Test("SIMD and scalar codepoint harvesters agree bit-for-bit across ASCII, French, and emoji")
    func simdVsScalarCodepointHarvesting() {
        let samples: [[UInt8]] = [
            [],
            Array("Hello, World! 0123456789".utf8),
            Array(String(repeating: "abcdef0123456789 ", count: 512).utf8),
            Array("Bonjour\u{202F}: «\u{202F}l’œuvre\u{202F}» — naïve façade, café & 🚀".utf8),
            Array((String(repeating: "a", count: 71) + "é" + String(repeating: "Z", count: 93)).utf8)
        ]
        for sample in samples {
            var simd = CodepointHarvester(includeBaseline: false)
            var scalar = CodepointHarvester(includeBaseline: false)
            simd.harvest(sample, backend: .simd)
            scalar.harvest(sample, backend: .scalar)
            #expect(simd.asciiLo == scalar.asciiLo)
            #expect(simd.asciiHi == scalar.asciiHi)
            #expect(simd.nonASCII == scalar.nonASCII)
            #expect(simd.sortedCodepoints == scalar.sortedCodepoints)
        }
    }

    @Test("SIMD and scalar whitespace collapsers agree bit-for-bit across edge alignments")
    func simdVsScalarWhitespaceCollapse() {
        let inputs = [
            "",
            "   \t\n\r  ",
            "singleword",
            "   hello    world\t\tfrom\n\n  esperluette   ",
            String(repeating: "abcdefghijklmno   pqrstuvwxyz0123456789\n\t", count: 64)
        ]
        for text in inputs {
            let bytes = Array(text.utf8)
            let simd = CodepointHarvester.collapseWhitespace(bytes, backend: .simd)
            let scalar = CodepointHarvester.collapseWhitespace(bytes, backend: .scalar)
            #expect(simd == scalar)
        }
        let collapsed = String(
            decoding: CodepointHarvester.collapseWhitespace(Array("  a   b\t\nc  ".utf8)),
            as: UTF8.self
        )
        #expect(collapsed == "a b c")
    }

    @Test("FontPipeline thins specs deterministically with content-hashed paths and swap @font-face")
    func fontThinningPipeline() async throws {
        var harvester = CodepointHarvester(includeBaseline: true)
        harvester.harvest("Esperluette — œuvre")
        let pipeline = FontPipeline(runner: StubFontRunner())
        let spec = FontThinningSpec(
            family: "SF Pro Web",
            sourcePath: "SFPro.woff2",
            pinnedAxes: ["wdth": 100],
            preload: false
        )
        let thinned = try await pipeline.thin(specs: [spec], harvester: harvester)
        #expect(thinned.count == 1)
        #expect(thinned[0].publicPath.hasPrefix("/assets/fonts/sf-pro-web-normal."))
        #expect(thinned[0].publicPath.hasSuffix(".woff2"))
        #expect(thinned[0].fontFaceRule.contains("font-display:swap"))
    }

    @Test("picture(...) emits AVIF/WebP <picture> with intrinsic dimensions and MWG fetchpriority")
    func responsiveImageMWG() {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/")
        var session = RenderSession()
        ViewRenderer.render(
            picture(
                sources: [
                    PictureSource(codec: .avif, basePath: "/assets/hero", widths: [800, 1200]),
                    PictureSource(codec: .webp, basePath: "/assets/hero", widths: [800, 1200])
                ],
                fallbackSrc: "/assets/hero.jpg",
                sizes: "(max-width: 44rem) 100vw, 44rem",
                alt: "Hero",
                width: 1200,
                height: 800,
                fetchPriority: "high"
            ),
            into: &session,
            scope: RenderScope(route: route)
        )
        let html = session.html.string
        #expect(html.contains("<picture>"))
        #expect(html.contains(#"type="image/avif""#))
        #expect(html.contains(#"type="image/webp""#))
        #expect(html.contains(#"width="1200" height="800""#))
        #expect(html.contains(#"fetchpriority="high""#))
        #expect(!html.contains(#"loading="lazy""#))
    }

    @Test("Symbol renders cached SVG and bubbles SymbolKey dependency upward")
    func symbolRendering() {
        let key = SymbolKey("arrow.up.right", weight: "medium", scale: "small")
        var registry = SymbolRegistry()
        registry.register(key, svg: #"<svg class="sym" aria-hidden="true"><path d="M0 0"/></svg>"#)
        var env = EnvironmentValues()
        env.symbols = registry
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/")
        var session = RenderSession()
        ViewRenderer.render(
            Symbol("arrow.up.right"),
            into: &session,
            scope: RenderScope(environment: env, route: route)
        )
        #expect(session.html.string.contains(#"<svg class="sym""#))
        #expect(session.preferences.value(for: UsedSymbolsPreferenceKey.self).contains(key))
    }

    @Test("Precompressor produces smaller gzip, zstd, and brotli variants via AemiHTTP")
    func precompressorCompression() {
        let payload = Array(
            String(repeating: "<section class=\"a\"><h1>Hello Esperluette</h1></section>\n", count: 80).utf8
        )
        let variants = Precompressor.compress(payload)
        #expect(variants.gzip != nil)
        #expect(variants.zstd != nil)
        if let gz = variants.gzip { #expect(gz.count < payload.count / 4) }
        if let zst = variants.zstd { #expect(zst.count < payload.count / 4) }
        #if canImport(Compression)
            #expect(variants.brotli != nil)
        #endif
    }

    @Test("OpenGraphGenerator renders deterministic 1200x630 SVG cards with wordmark and accent capsule")
    func openGraphCardSVG() {
        let spec = OpenGraphCardSpec(
            outputPath: "/tmp/unused.png",
            brand: OpenGraphBrand(bold: "aemi", light: "studio", host: "aemi.studio"),
            title: "Cami Calendar",
            subtitle: "Native calendar widget for iPhone, iPad and Mac.",
            footer: "Non-profit side project",
            accentSegments: [
                OpenGraphAccentSegment(color: "#F05138", share: 0.7),
                OpenGraphAccentSegment(color: "#555555", share: 0.3)
            ]
        )
        let svg = OpenGraphGenerator.renderSVG(spec)
        #expect(svg.contains(#"width="1200" height="630""#))
        #expect(svg.contains("Cami Calendar"))
        #expect(svg.contains(#"<tspan font-weight="700">aemi</tspan>"#))
        #expect(svg.contains("#F05138"))
    }
}
