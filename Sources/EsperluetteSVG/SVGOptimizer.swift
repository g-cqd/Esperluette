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
/// 3. **Competitive Arbiter** (`esvg` philosophy): evaluates direct simplification vs.
///    Raph Levien (`kurbo`) smooth cubic reduction, followed by bounded monotone Douglas–Peucker,
///    Farin/Lachance cubic→quad, circular arc fitting & merging, tangent-protected rounding,
///    and globally optimal DP encoding (`SVGD.js`).
/// 4. Multipass convergence (up to `options.maxPasses`) and strict never-grow guarantee.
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

        var bestString = d
        var bestSegments = parsed.segments
        var currentSegments = parsed.segments

        for _ in 0 ..< options.maxPasses {
            let direct = runPipeline(
                currentSegments,
                reduceCurves: false,
                tolerance: tol,
                precision: precision,
                allowedError: allowed,
                options: options
            )
            var winner = direct
            if options.reduceCurves {
                let reduced = runPipeline(
                    currentSegments,
                    reduceCurves: true,
                    tolerance: tol,
                    precision: precision,
                    allowedError: allowed,
                    options: options
                )
                if isBetter(reduced, than: winner) { winner = reduced }
            }
            guard isBetter(winner, thanString: bestString, segments: bestSegments) else {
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
        tolerance: Double,
        precision: Int,
        allowedError: Double,
        options: SVGOptimizeOptions
    ) -> CandidateResult {
        var segs = input
        if let first = segs.first {
            if case .moveTo = first {} else { segs.insert(.moveTo(.zero), at: 0) }
        }
        if reduceCurves {
            segs = SVGCubicReducer.reduceSmoothRuns(
                segs,
                accuracy: tolerance,
                optimalSubdivision: options.optimalSubdivision,
                backend: options.backend
            )
        }
        segs = SVGPathRewriter.simplifyGeometry(
            segs,
            tolerance: tolerance,
            precision: precision,
            options: options
        )
        if options.simplifyPolylines && !options.preserveVertices {
            segs = SVGPolylineSimplifier.simplifyLineRuns(
                segs,
                tolerance: tolerance,
                backend: options.backend
            )
        }
        segs = SVGPathRounder.round(segs, precision: precision, allowedError: allowedError)
        segs = SVGPathRounder.cleanup(segs, convertToZ: true)
        return CandidateResult(segments: segs, encoded: SVGPathEncoder.encode(segs, precision: precision))
    }

    private static func countPoints(_ segments: [SVGCanonSegment]) -> Int {
        segments.reduce(0) { $0 + $1.pointCount }
    }
}
