internal import Foundation

/// Result of optimizing an SVG path `d` string or complete `<svg>` document.
public struct SVGOptimizationResult: Sendable, Hashable {
    public let output: String
    public let stats: SVGOptimizationStats
}

/// Unified, hardware-accelerated SVG path & document optimizer for Esperluette.
///
/// Pipeline:
/// 1. Parse full SVG path grammar (`SVGPathParser`).
/// 2. Compute exact analytic bounding box & resolve scale-relative precision (`SVGD.js`).
/// 3. **Zero-Compounding Competitive Arbiter**:
///    - Evaluates direct simplification vs. ellipse-first + Raph Levien (`kurbo` + near-miss
///      extrema + global knot DP) smooth cubic reduction with split error budgets.
///    - Applies exact Imai–Iri local-Fréchet polyline DP, Farin/Lachance cubic→quad, circular
///      & elliptical arc fitting, tangent-protected rounding, SIMD lattice snapping, closed-subpath
///      cyclic rotation, and globally optimal DP encoding (`SVGD.js`).
///    - Strictly verifies final rounded candidates against the **original** parsed path via
///      SIMD two-sided symmetric Hausdorff distance (`SVGErrorVerifier`) so errors never compound.
public enum SVGOptimizer {
    public static func optimizePath(
        _ d: String,
        options: SVGOptimizeOptions = SVGOptimizeOptions(),
        referenceSize: Double? = nil
    ) -> SVGOptimizationResult {
        let parsed = SVGPathParser.parse(d)
        let origBytes = d.utf8.count
        let origCmds = parsed.rawCommandCount
        let origPts = parsed.rawPointCount
        guard !parsed.segments.isEmpty else {
            return SVGOptimizationResult(
                output: "",
                stats: SVGOptimizationStats(
                    originalBytes: origBytes,
                    optimizedBytes: 0,
                    originalCommands: origCmds,
                    optimizedCommands: 0,
                    originalPoints: origPts,
                    optimizedPoints: 0
                )
            )
        }

        let bounds = SVGGeometry.exactBounds(of: parsed.segments)
        let size = referenceSize ?? bounds.maxDimension
        let precision = SVGGeometry.resolvePrecision(options.precision, maxDimension: size)
        let tol = options.tolerance ?? pow(10.0, Double(-precision))
        let allowed = max(tol, 0.5 * pow(10.0, Double(-precision)))
        // Allow up to 0.05% of viewBox for exact 4-cubic->circle conversion (kappa=0.5523 has 0.027% inherent radial gap),
        // while still strictly capping total deviation so errors NEVER compound across stages.
        let arcAllowance = options.makeArcs ? min(options.arcThreshold * tol, 0.0005 * max(1.0, size)) : 0.0
        let verifyCap = max(allowed * 1.15, arcAllowance)

        var bestString = d
        var bestSegments = parsed.segments
        var currentSegments = parsed.segments

        for _ in 0 ..< options.maxPasses {
            let candidates = buildCandidates(
                currentSegments,
                original: parsed.segments,
                tolerance: tol,
                precision: precision,
                allowedError: allowed,
                verifyCap: verifyCap,
                options: options
            )
            var bestRound: CandidateResult?
            for cand in candidates {
                if let existing = bestRound {
                    if isBetter(cand, than: existing) { bestRound = cand }
                } else {
                    bestRound = cand
                }
            }
            guard let winner = bestRound, isBetter(winner, thanString: bestString, segments: bestSegments) else {
                break
            }
            bestString = winner.encoded
            bestSegments = winner.segments
            currentSegments = winner.segments
        }

        return SVGOptimizationResult(
            output: bestString,
            stats: SVGOptimizationStats(
                originalBytes: origBytes,
                optimizedBytes: bestString.utf8.count,
                originalCommands: origCmds,
                optimizedCommands: bestSegments.count,
                originalPoints: origPts,
                optimizedPoints: countPoints(bestSegments)
            )
        )
    }

    private struct CandidateResult {
        let segments: [SVGCanonSegment]
        let encoded: String
    }

    // swiftlint:disable:next function_parameter_count
    private static func buildCandidates(
        _ input: [SVGCanonSegment],
        original: [SVGCanonSegment],
        tolerance: Double,
        precision: Int,
        allowedError: Double,
        verifyCap: Double,
        options: SVGOptimizeOptions
    ) -> [CandidateResult] {
        var out: [CandidateResult] = []
        let specs: [(Bool, Double, Double)] =
            options.reduceCurves
            ? [(false, 0, tolerance * 0.75), (true, tolerance * 0.55, tolerance * 0.35)]
            : [(false, 0, tolerance * 0.75)]
        for (reduce, curveBudget, rewriteBudget) in specs {
            let cand = runPipeline(
                input,
                reduceCurves: reduce,
                curveBudget: curveBudget,
                rewriteBudget: rewriteBudget,
                precision: precision,
                allowedError: allowedError,
                options: options
            )
            if SVGErrorVerifier.isWithinTolerance(
                original: original,
                candidate: cand.segments,
                maxError: verifyCap,
                backend: options.backend
            ) {
                out.append(cand)
            }
        }

        // Fallback: if both aggressive candidates exceeded budget on an extreme curve, run pure rounding.
        if out.isEmpty {
            let rounded = SVGPathRounder.round(original, precision: precision, allowedError: allowedError)
            let cleaned = SVGPathRounder.cleanup(rounded, convertToZ: true)
            out.append(
                CandidateResult(segments: cleaned, encoded: SVGPathEncoder.encode(cleaned, precision: precision))
            )
        }
        return out
    }

    private static func isBetter(_ lhs: CandidateResult, than rhs: CandidateResult) -> Bool {
        isBetter(lhs, thanString: rhs.encoded, segments: rhs.segments)
    }

    private static func isBetter(
        _ candidate: CandidateResult,
        thanString existing: String,
        segments: [SVGCanonSegment]
    ) -> Bool {
        let candBytes = candidate.encoded.utf8.count
        let oldBytes = existing.utf8.count
        if candBytes != oldBytes { return candBytes < oldBytes }
        return countPoints(candidate.segments) < countPoints(segments)
    }

    // swiftlint:disable:next function_parameter_count
    private static func runPipeline(
        _ input: [SVGCanonSegment],
        reduceCurves: Bool,
        curveBudget: Double,
        rewriteBudget: Double,
        precision: Int,
        allowedError: Double,
        options: SVGOptimizeOptions
    ) -> CandidateResult {
        var segs = input
        if let first = segs.first {
            if case .moveTo = first {} else { segs.insert(.moveTo(.zero), at: 0) }
        }
        // Collapse exact closed ellipses/circles FIRST so curve reduction never distorts clean rings.
        if options.makeArcs {
            let maxDim = max(1.0, SVGGeometry.exactBounds(of: segs).maxDimension)
            let ellipseTol = max(rewriteBudget, min(options.arcThreshold * allowedError, 0.0005 * maxDim))
            segs = SVGPathRewriter.collapseClosedEllipses(
                segs,
                tolerance: ellipseTol,
                backend: options.backend
            )
        }
        if reduceCurves {
            segs = SVGCubicReducer.reduceSmoothRuns(
                segs,
                accuracy: curveBudget,
                optimalSubdivision: options.optimalSubdivision,
                backend: options.backend
            )
        }
        segs = SVGPathRewriter.simplifyGeometry(
            segs,
            tolerance: rewriteBudget,
            precision: precision,
            options: options
        )
        if options.simplifyPolylines && !options.preserveVertices {
            segs = SVGPolylineSimplifier.simplifyLineRuns(
                segs,
                tolerance: rewriteBudget,
                exactDP: options.exactPolylineDP,
                backend: options.backend
            )
        }
        let unrounded = segs
        var rounded = SVGPathRounder.round(unrounded, precision: precision, allowedError: allowedError)
        if options.latticeSnap {
            rounded = SVGPathCombinatorics.latticeSnapCubics(
                unrounded: unrounded,
                rounded: rounded,
                precision: precision,
                backend: options.backend
            )
        }
        var cleaned = SVGPathRounder.cleanup(rounded, convertToZ: true)
        cleaned = SVGPathCombinatorics.optimizeClosedSubpathStarts(cleaned, precision: precision)
        return CandidateResult(segments: cleaned, encoded: SVGPathEncoder.encode(cleaned, precision: precision))
    }

    private static func countPoints(_ segments: [SVGCanonSegment]) -> Int {
        segments.reduce(0) { $0 + $1.pointCount }
    }
}
