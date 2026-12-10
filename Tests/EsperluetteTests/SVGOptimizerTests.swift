import Esperluette
import EsperluetteSVG
import Foundation
import Testing

@Suite("EsperluetteSVG · Hardware-Accelerated Curve & Point Optimizer")
struct SVGOptimizerTests {
    @Test("All 3 backends (scalar, SIMD NEON/AVX2, Accelerate vDSP) agree within machine epsilon")
    func differentialKernelParity() {
        let count = 257
        var xs: [Double] = []
        var ys: [Double] = []
        xs.reserveCapacity(count)
        ys.reserveCapacity(count)
        for i in 0 ..< count {
            let t = Double(i) / Double(count - 1)
            xs.append(t * 100.0 + sin(t * 17.0) * 0.4)
            ys.append(cos(t * 9.0) * 3.5 + t * 20.0)
        }
        let a = SVGVec2(x: xs[0], y: ys[0])
        let b = SVGVec2(x: xs[count - 1], y: ys[count - 1])
        let devScalar = SVGKernelDispatch.polylineMaxDeviation(
            xs: xs,
            ys: ys,
            range: 1 ..< (count - 1),
            chordStart: a,
            chordEnd: b,
            tolerance: 0.05,
            backend: .scalar
        )
        for backend in [SVGKernelBackend.simd, .accelerate] {
            let dev = SVGKernelDispatch.polylineMaxDeviation(
                xs: xs,
                ys: ys,
                range: 1 ..< (count - 1),
                chordStart: a,
                chordEnd: b,
                tolerance: 0.05,
                backend: backend
            )
            #expect(abs(dev.maxDistanceSquared - devScalar.maxDistanceSquared) < 1e-9)
            #expect(dev.splitIndex == devScalar.splitIndex)
            #expect(dev.firstTurnIndex == devScalar.firstTurnIndex)
        }

        // Cubic moments prefix + Farin degree reduction across 65 cubics
        var soa = SVGCubicSoA(capacity: 65)
        for i in 0 ..< 65 {
            let k = Double(i)
            soa.append(
                p0: SVGVec2(x: k, y: sin(k)),
                p1: SVGVec2(x: k + 0.3, y: sin(k) + 0.7),
                p2: SVGVec2(x: k + 0.7, y: cos(k) - 0.2),
                p3: SVGVec2(x: k + 1.0, y: cos(k))
            )
        }
        let momScalar = SVGKernelDispatch.cubicMomentPrefix(soa, backend: .scalar)
        let momSIMD = SVGKernelDispatch.cubicMomentPrefix(soa, backend: .simd)
        for i in 0 ..< 65 {
            #expect(abs(momScalar.area[i] - momSIMD.area[i]) < 1e-9)
            #expect(abs(momScalar.mx[i] - momSIMD.mx[i]) < 1e-8)
            #expect(abs(momScalar.my[i] - momSIMD.my[i]) < 1e-8)
        }

        let degScalar = SVGKernelDispatch.cubicDegreeReduceBatch(soa, backend: .scalar)
        let degSIMD = SVGKernelDispatch.cubicDegreeReduceBatch(soa, backend: .simd)
        for i in 0 ..< 65 {
            #expect(abs(degScalar.qx[i] - degSIMD.qx[i]) < 1e-12)
            #expect(abs(degScalar.qy[i] - degSIMD.qy[i]) < 1e-12)
            #expect(abs(degScalar.error[i] - degSIMD.error[i]) < 1e-12)
        }

        // Batch cubic eval + circle error
        let ts = (0 ..< 33).map { Double($0) / 32.0 }
        let evalScalar = SVGKernelDispatch.evalCubicBatch(
            p0: SVGVec2(x: 10, y: 0),
            p1: SVGVec2(x: 10, y: 5.5228),
            p2: SVGVec2(x: 5.5228, y: 10),
            p3: SVGVec2(x: 0, y: 10),
            ts: ts,
            backend: .scalar
        )
        let evalSIMD = SVGKernelDispatch.evalCubicBatch(
            p0: SVGVec2(x: 10, y: 0),
            p1: SVGVec2(x: 10, y: 5.5228),
            p2: SVGVec2(x: 5.5228, y: 10),
            p3: SVGVec2(x: 0, y: 10),
            ts: ts,
            backend: .simd
        )
        for i in 0 ..< ts.count {
            #expect(abs(evalScalar.xs[i] - evalSIMD.xs[i]) < 1e-12)
            #expect(abs(evalScalar.ys[i] - evalSIMD.ys[i]) < 1e-12)
        }
        let errScalar = SVGKernelDispatch.circleMaxError(
            xs: evalScalar.xs,
            ys: evalScalar.ys,
            center: .zero,
            radius: 10,
            backend: .scalar
        )
        for backend in [SVGKernelBackend.simd, .accelerate] {
            let err = SVGKernelDispatch.circleMaxError(
                xs: evalScalar.xs,
                ys: evalScalar.ys,
                center: .zero,
                radius: 10,
                backend: backend
            )
            #expect(abs(err - errScalar) < 1e-12)
        }
    }

    @Test("SVG path parser handles compact grammar, implicit repetitions, and compact arc flags")
    func pathGrammarParsing() {
        let parsed = SVGPathParser.parse("M.5.5 10-2.5h5v-3a1 1 0 0110 10s2 3 4 5t2 2z")
        #expect(parsed.segments.count == 8)
        if case .moveTo(let m) = parsed.segments[0] {
            #expect(m == SVGVec2(x: 0.5, y: 0.5))
        } else {
            Issue.record("Expected initial moveTo")
        }
        if case .arcTo(let arc) = parsed.segments[4] {
            #expect(arc.largeArc == false)
            #expect(arc.sweep == true)
            #expect(arc.rx == 1.0 && arc.ry == 1.0)
        } else {
            Issue.record("Expected compact-flag arcTo")
        }
    }

    @Test("Levien moment-matching cubic reducer collapses 16-segment subdivided curve to <= 3 cubics")
    func levienSmoothCubicReduction() {
        // Subdivide a single smooth cubic wave into 16 subsegments.
        let base = SVGGeometry.CubicSeg(
            p0: SVGVec2(x: 0, y: 0),
            p1: SVGVec2(x: 30, y: 80),
            p2: SVGVec2(x: 70, y: -40),
            p3: SVGVec2(x: 100, y: 20)
        )
        var segs: [SVGCanonSegment] = [.moveTo(base.p0)]
        for i in 0 ..< 16 {
            let sub = base.subsegment((Double(i) / 16.0) ..< (Double(i + 1) / 16.0))
            segs.append(.cubicTo(.init(c1: sub.p1, c2: sub.p2, end: sub.p3)))
        }
        let reduced = SVGCubicReducer.reduceSmoothRuns(segs, accuracy: 0.05, backend: .simd)
        #expect(reduced.count <= 4)  // M + 1..3 cubics (down from 17 segments!)
        #expect(reduced.last?.endPoint?.distance(to: base.p3) ?? 99 < 1e-9)
    }

    @Test("Exact Farin/Lachance degree reduction converts elevated quadratic to Q and rejects genuine S-cubic")
    func exactCubicToQuadReduction() {
        let p0 = SVGVec2(x: 0, y: 0)
        let q1 = SVGVec2(x: 12, y: 24)
        let p3 = SVGVec2(x: 30, y: 0)
        let elevated = SVGCanonSegment.Cubic(
            c1: p0.lerp(q1, t: 2.0 / 3.0),
            c2: p3.lerp(q1, t: 2.0 / 3.0),
            end: p3
        )
        let quad = SVGPathRewriter.cubicToQuadExact(elevated, start: p0, tolerance: 1e-6)
        #expect(quad != nil)
        #expect(quad!.c1.distance(to: q1) < 1e-9)

        let sCurve = SVGCanonSegment.Cubic(
            c1: SVGVec2(x: 5, y: 40),
            c2: SVGVec2(x: 25, y: -40),
            end: p3
        )
        #expect(SVGPathRewriter.cubicToQuadExact(sCurve, start: p0, tolerance: 0.1) == nil)
    }

    @Test("Multi-cubic circle merges into compact arcs with drastically fewer points")
    func multiCubicCircleToArcs() {
        let r = 50.0
        let k = r * 0.5522847498
        let circlePath =
            "M\(r) 0 C\(r) \(k) \(k) \(r) 0 \(r) "
            + "C\(-k) \(r) \(-r) \(k) \(-r) 0 "
            + "C\(-r) \(-k) \(-k) \(-r) 0 \(-r) "
            + "C\(k) \(-r) \(r) \(-k) \(r) 0 Z"
        let res = SVGOptimizer.optimizePath(circlePath)
        #expect(res.output.contains("a") || res.output.contains("A"))
        #expect(res.stats.optimizedPoints < res.stats.originalPoints)
        #expect(res.stats.optimizedBytes < res.stats.originalBytes / 2)
    }

    @Test("Bounded monotone Douglas-Peucker removes collinear points while preserving reversal spikes")
    func polylineSimplificationAndVisvalingam() {
        // Collinear noisy run + sharp spike reversal
        let d = "M0 0 L20 0.01 L40 -0.01 L60 0 L100 0 L50 0.02 L100 0"
        var opts = SVGOptimizeOptions(precision: .fixed(2), tolerance: 0.05)
        opts.reduceCurves = false
        let res = SVGOptimizer.optimizePath(d, options: opts)
        #expect(res.stats.optimizedCommands < res.stats.originalCommands)
        // Must keep the reversal back to x=50 (not collapse straight 0 -> 100!)
        #expect(res.output.contains("50") || res.output.contains("-50"))

        // Regression: early 0 -> n-1 collinear collapse must not overflow Int.max + 1 in keptIndicesExactDP.
        let flatX = [0.0, 10.0, 20.0, 30.0, 40.0]
        let flatY = [0.0, 0.0, 0.0, 0.0, 0.0]
        #expect(SVGPathCombinatorics.keptIndicesExactDP(xs: flatX, ys: flatY, tolerance: 0.01) == [0, 4])

        // Visvalingam-Whyte O(n log n) effective area on a noisy triangular ridge
        var pts: [SVGVec2] = []
        for i in 0 ..< 51 {
            let x = Double(i) * 2.0
            let ridge = 40.0 * (1.0 - abs(Double(i - 25)) / 25.0)
            let jitter = (i == 0 || i == 25 || i == 50) ? 0.0 : sin(Double(i) * 1.7) * 0.04
            pts.append(SVGVec2(x: x, y: ridge + jitter))
        }
        let simplified = SVGPolylineSimplifier.simplifyVisvalingamWhyte(points: pts, minTriangleArea: 5.0)
        #expect(simplified.count == 3)
        #expect(simplified[1] == SVGVec2(x: 50, y: 40))
    }

    @Test("Document optimizer converts shapes when shorter, never grows minimal SVGs, and integrates with SiteBuilder")
    func documentAndSiteBuilderIntegration() throws {
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
            <rect x="0" y="0" width="100" height="100" fill="none"/>
            <path d="M 10.0000 10.0000 L 20.0000 10.0000 L 30.0000 10.0000 L 90.0000 10.0000 L 90.0000 90.0000 L 10.0000 90.0000 Z"/>
            </svg>
            """
        let docRes = SVGOptimizer.optimizeDocument(svg)
        #expect(docRes.stats.optimizedBytes < docRes.stats.originalBytes)
        #expect(docRes.stats.optimizedPoints < docRes.stats.originalPoints)
        #expect(docRes.output.contains("h80v80H10z") || docRes.output.contains("H90V90H10z"))

        // Already minimal path never grows
        let tiny = "M0 0h10v10H0z"
        let tinyRes = SVGOptimizer.optimizePath(tiny)
        #expect(tinyRes.output.utf8.count <= tiny.utf8.count)

        // SiteBuilder opt-in feature test
        let htmlWithSVG = "<p>hi</p>\(svg)"
        let optHTML = SVGOptimizer.optimizeInlineSVGs(in: htmlWithSVG)
        #expect(optHTML.utf8.count < htmlWithSVG.utf8.count)
    }

    @Test("Reverse SVG 2 primitive recovery detects circle, ellipse, rounded rect, and concentric stroked rings")
    func nativeSVG2PrimitiveRecovery() {
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">
            <path d="M100 50 C100 77.614237 77.614237 100 50 100 C22.385763 100 0 77.614237 0 50 C0 22.385763 22.385763 0 50 0 C77.614237 0 100 22.385763 100 50 Z" fill="#000"/>
            <path d="M20 120 H80 A10 10 0 0 1 90 130 V170 A10 10 0 0 1 80 180 H20 A10 10 0 0 1 10 170 V130 A10 10 0 0 1 20 120 Z" fill="#f00"/>
            <path d="M150 100 A40 40 0 1 0 150 180 A40 40 0 1 0 150 100 Z M150 112 A28 28 0 1 1 150 168 A28 28 0 1 1 150 112 Z" fill="currentColor"/>
            </svg>
            """
        let res = SVGOptimizer.optimizeDocument(svg)
        #expect(res.output.contains("<circle cx=\"50\" cy=\"50\" r=\"50\" fill=\"#000\"/>"))
        #expect(res.output.contains("<rect x=\"10\" y=\"120\" width=\"80\" height=\"60\" rx=\"10\" fill=\"#f00\"/>"))
        #expect(
            res.output.contains(
                "<circle cx=\"150\" cy=\"140\" r=\"34\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"12\"/>"
            )
        )
    }

    @Test("Zero-compounding Hausdorff verifier matches scalar vs SIMD and rejects non-circular squircles as rect")
    func zeroCompoundingAndSquircleGuard() {
        let a = SVGPathParser.parse("M0 0 C30 80 70 -40 100 20").segments
        let b = SVGPathParser.parse("M0 0 C30 81 70 -41 100 20").segments
        let hScalar = SVGErrorVerifier.symmetricHausdorff(original: a, candidate: b, backend: .scalar)
        let hSIMD = SVGErrorVerifier.symmetricHausdorff(original: a, candidate: b, backend: .simd)
        #expect(abs(hScalar - hSIMD) < 1e-10)
        #expect(hSIMD > 0.2 && hSIMD < 1.0)

        // Exact Imai-Iri DP never keeps more vertices than greedy Douglas-Peucker
        var xs: [Double] = []
        var ys: [Double] = []
        for i in 0 ..< 48 {
            let th = Double(i) * .pi / 47.0
            xs.append(cos(th) * 100.0)
            ys.append(sin(th) * 100.0)
        }
        let dp = SVGPolylineSimplifier.keptIndicesBoundedDP(xs: xs, ys: ys, tolerance: 2.0, backend: .simd)
        let exact = SVGPathCombinatorics.keptIndicesExactDP(xs: xs, ys: ys, tolerance: 2.0, backend: .simd)
        #expect(exact.count <= dp.count)

        // Apple continuous-corner squircle (handle ratio ~0.674 != circular 0.5523) must NOT be misclassified
        // as a circular <rect rx> at tight tolerance
        let squircle =
            "M40 0 L80 0 C93.5 0 100 6.5 100 20 L100 60 C100 73.5 93.5 80 80 80 L40 80 C26.5 80 20 73.5 20 60 L20 20 C20 6.5 26.5 0 40 0 Z"
        let parsed = SVGPathParser.parse(squircle).segments
        #expect(SVGPrimitiveDetector.detect(in: parsed, tolerance: 0.05, precision: 2) == nil)
    }

    @Test("SiteFeatures(optimizeSVGs: true, svgPreset: .tight) optimizes dist/ inline SVGs without mutating sources")
    func siteBuilderTightSVGOptimization() throws {
        struct SVGDemoPage: Page {
            static let routePath = "/"
            var metadata: PageMetadata { PageMetadata(title: "SVG Demo", description: "SVG dist optimization test.") }
            var body: some View {
                HTMLFlow.main {
                    HTMLFlow.h1 { "SVG Demo" }
                    HTMLFlow.rawHTML(
                        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 100\">"
                            + "<path d=\"M 10.0000 10.0000 L 50.0000 10.0000 L 90.0000 10.0000 "
                            + "L 90.0000 90.0000 L 10.0000 90.0000 Z\"/></svg>"
                    )
                }
            }
        }
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-svg-dist-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let route = RouteContext(
            siteHost: "svg.example",
            siteBaseURL: "https://svg.example",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/"]
        )
        let config = SiteBuildConfig(
            title: "SVG Demo",
            summary: "Verifies tight preset build-time dist SVG optimization.",
            siteHost: "svg.example",
            siteBaseURL: "https://svg.example",
            mode: .release,
            hosting: .cloudflarePages,
            features: SiteFeatures(optimizeSVGs: true, svgPreset: .tight)
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(SVGDemoPage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)
        let html = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(!html.contains("10.0000"))
        #expect(html.contains("<rect x=\"10\" y=\"10\" width=\"80\" height=\"80\"/>") || html.contains("h80v80"))
    }
}
