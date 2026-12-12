internal import Foundation

/// State-of-the-art G¹-continuous smooth cubic Bézier path reduction based on Raph Levien's
/// `kurbo` algorithm (2022–2023):
/// - Splits subpaths at corners (`|cross| > |dot| * angleThreshold`) into maximal smooth curve runs.
/// - Computes analytic Green's theorem signed area & first-moment prefix sums in SIMD (`O(1)` range queries).
/// - Solves the quartic area+moment equations for optimal G¹ cubic handle lengths `(d0, d1)`.
/// - Verifies candidate fits with Tiller–Hanson normal-ray + "spicy" arc-length Fréchet error
///   and Levien's ReLU control-arm bump penalty (`elbow = 0.65, slope = 2.0`).
public enum SVGCubicReducer {
    static let sampleCount: Int = 16
    private static let cornerAngleThreshold: Double = 2e-2
    private static let bumpPenaltyElbow: Double = 0.65
    private static let bumpPenaltySlope: Double = 2.0

    struct FitMatch {
        let cubic: SVGGeometry.CubicSeg
        let errorSquared: Double
    }

    struct UnitCandidate {
        let cubic: SVGGeometry.CubicSeg
        let d0: Double
        let d1: Double
    }

    public static func reduceSmoothRuns(
        _ segments: [SVGCanonSegment],
        accuracy: Double,
        optimalSubdivision: Bool = false,
        backend: SVGKernelBackend = .simd
    ) -> [SVGCanonSegment] {
        guard accuracy > 0, segments.count >= 3 else { return segments }

        var out: [SVGCanonSegment] = []
        out.reserveCapacity(segments.count)
        var cur = SVGVec2.zero
        var subStart = SVGVec2.zero
        var run: [SVGGeometry.CubicSeg] = []
        var origRun: [SVGCanonSegment] = []

        func flushRun() {
            guard !run.isEmpty else { return }
            if run.count >= 2 {
                let reduced = reduceRun(run, accuracy: accuracy, optimal: optimalSubdivision, backend: backend)
                if reduced.count < run.count {
                    for c in reduced { out.append(.cubicTo(.init(c1: c.p1, c2: c.p2, end: c.p3))) }
                } else {
                    out.append(contentsOf: origRun)
                }
            } else {
                out.append(contentsOf: origRun)
            }
            run.removeAll(keepingCapacity: true)
            origRun.removeAll(keepingCapacity: true)
        }

        for seg in segments {
            if let cubic = elevatedCubic(seg, from: cur) {
                if isCorner(previous: run.last, next: cubic) { flushRun() }
                run.append(cubic)
                origRun.append(seg)
                cur = cubic.p3
                continue
            }
            flushRun()
            out.append(seg)
            switch seg {
                case .moveTo(let p):
                    cur = p
                    subStart = p
                case .closePath:
                    cur = subStart
                case .lineTo(let p):
                    cur = p
                case .arcTo(let a):
                    cur = a.end
                default:
                    break
            }
        }
        flushRun()
        return out
    }

    private static func elevatedCubic(_ seg: SVGCanonSegment, from cur: SVGVec2) -> SVGGeometry.CubicSeg? {
        switch seg {
            case .cubicTo(let c):
                return SVGGeometry.CubicSeg(p0: cur, p1: c.c1, p2: c.c2, p3: c.end)
            case .quadTo(let q):
                return SVGGeometry.CubicSeg(
                    p0: cur,
                    p1: cur.lerp(q.c1, t: 2.0 / 3.0),
                    p2: q.end.lerp(q.c1, t: 2.0 / 3.0),
                    p3: q.end
                )
            default:
                return nil
        }
    }

    private static func isCorner(previous: SVGGeometry.CubicSeg?, next: SVGGeometry.CubicSeg) -> Bool {
        guard let prev = previous, let tPrev = prev.endTangent(), let tCur = next.startTangent() else {
            return false
        }
        let dot = tPrev.dot(tCur)
        let cross = abs(tPrev.cross(tCur))
        return dot <= 0 || cross > dot * cornerAngleThreshold
    }

    private static func reduceRun(
        _ cubics: [SVGGeometry.CubicSeg],
        accuracy: Double,
        optimal: Bool,
        backend: SVGKernelBackend
    ) -> [SVGGeometry.CubicSeg] {
        let model = SmoothRunModel(cubics: cubics, backend: backend)
        var out: [SVGGeometry.CubicSeg] = []
        if optimal {
            if cubics.count <= 24, let dp = fitGlobalKnotDP(model: model, accuracy: accuracy) {
                return dp
            }
            fitOptimal(model: model, range: 0.0 ..< 1.0, accuracy: accuracy, into: &out)
        } else {
            fitAdaptive(model: model, range: 0.0 ..< 1.0, accuracy: accuracy, depth: 0, into: &out)
        }
        return out
    }

    /// Global shortest-path DAG-DP over original smooth-run knots (`m <= 24`):
    /// finds the provably minimum-segment cubic replacement across original knot boundaries.
    private static func fitGlobalKnotDP(
        model: SmoothRunModel,
        accuracy: Double
    ) -> [SVGGeometry.CubicSeg]? {
        let m = model.cubics.count
        guard m >= 2 else { return nil }
        let invM = 1.0 / Double(m)
        var bestCount = Array(repeating: Int.max, count: m + 1)
        var prevIdx = Array(repeating: -1, count: m + 1)
        var edgeCubic = [SVGGeometry.CubicSeg?](repeating: nil, count: m + 1)
        bestCount[0] = 0

        for i in 0 ..< m where bestCount[i] < Int.max {
            let nextCount = bestCount[i] + 1
            if nextCount >= bestCount[m] { continue }
            // Base edge i -> i+1 keeps the original cubic with zero error.
            if nextCount < bestCount[i + 1] {
                bestCount[i + 1] = nextCount
                prevIdx[i + 1] = i
                edgeCubic[i + 1] = model.cubics[i]
            }
            for j in stride(from: m, through: i + 2, by: -1) {
                if nextCount >= bestCount[j] { continue }
                let range = (Double(i) * invM) ..< (Double(j) * invM)
                if let fit = fitSingleCubic(model: model, range: range, accuracy: accuracy) {
                    bestCount[j] = nextCount
                    prevIdx[j] = i
                    edgeCubic[j] = fit.cubic
                }
            }
        }

        guard bestCount[m] < m else { return nil }
        var chain: [SVGGeometry.CubicSeg] = []
        var cur = m
        while cur > 0 {
            guard let seg = edgeCubic[cur] else { return nil }
            chain.append(seg)
            cur = prevIdx[cur]
        }
        return chain.reversed()
    }

    private static func fitAdaptive(
        model: SmoothRunModel,
        range: Range<Double>,
        accuracy: Double,
        depth: Int,
        into out: inout [SVGGeometry.CubicSeg]
    ) {
        if let fit = fitSingleCubic(model: model, range: range, accuracy: accuracy) {
            out.append(fit.cubic)
            return
        }
        let mid = 0.5 * (range.lowerBound + range.upperBound)
        if depth >= 8 || mid == range.lowerBound || mid == range.upperBound {
            let s = model.sample(range.lowerBound)
            let e = model.sample(range.upperBound)
            out.append(
                SVGGeometry.CubicSeg(
                    p0: s.point,
                    p1: s.point.lerp(e.point, t: 1.0 / 3.0),
                    p2: e.point.lerp(s.point, t: 1.0 / 3.0),
                    p3: e.point
                )
            )
            return
        }
        fitAdaptive(model: model, range: range.lowerBound ..< mid, accuracy: accuracy, depth: depth + 1, into: &out)
        fitAdaptive(model: model, range: mid ..< range.upperBound, accuracy: accuracy, depth: depth + 1, into: &out)
    }

    private static func fitOptimal(
        model: SmoothRunModel,
        range: Range<Double>,
        accuracy: Double,
        into out: inout [SVGGeometry.CubicSeg]
    ) {
        if let fit = fitSingleCubic(model: model, range: range, accuracy: accuracy) {
            out.append(fit.cubic)
            return
        }
        var t0 = range.lowerBound
        let tEnd = range.upperBound
        var guardCount = 0
        while t0 < tEnd && guardCount < model.cubics.count + 2 {
            guardCount += 1
            if let full = fitSingleCubic(model: model, range: t0 ..< tEnd, accuracy: accuracy) {
                out.append(full.cubic)
                return
            }
            let nextT = SVGPolySolver.solveBracketed(lo: t0, hi: tEnd, tolerance: 1e-4, maxIterations: 16) { x in
                guard x > t0 + 1e-6 else { return -accuracy }
                if let f = fitSingleCubic(model: model, range: t0 ..< x, accuracy: accuracy) {
                    return sqrt(f.errorSquared) - accuracy
                }
                return accuracy
            }
            guard let seg = fitSingleCubic(model: model, range: t0 ..< nextT, accuracy: accuracy) else {
                fitAdaptive(model: model, range: t0 ..< tEnd, accuracy: accuracy, depth: 0, into: &out)
                return
            }
            out.append(seg.cubic)
            t0 = nextT
        }
    }

    private static func fitSingleCubic(
        model: SmoothRunModel,
        range: Range<Double>,
        accuracy: Double
    ) -> FitMatch? {
        let start = model.sample(range.lowerBound)
        let end = model.sample(range.upperBound)
        let d = end.point - start.point
        let chord2 = d.lengthSquared
        let acc2 = accuracy * accuracy
        if chord2 <= acc2 {
            return tryFitLine(model: model, range: range, start: start.point, end: end.point, acc2: acc2)
        }
        guard let st = start.tangent, let et = end.tangent else { return nil }
        let th = atan2(d.y, d.x)
        let th0 = mod2Pi(atan2(st.y, st.x) - th)
        let th1 = mod2Pi(th - atan2(et.y, et.x))

        let mom = model.moments(over: range)
        let area = mom.area - d.x * (start.point.y + 0.5 * d.y)
        let dy3 = d.y / 3.0
        var x =
            mom.mx
            - d.x * (start.point.x * start.point.y + 0.5 * (start.point.x * d.y + start.point.y * d.x) + dy3 * d.x)
        var y = mom.my - d.x * (start.point.y * start.point.y + start.point.y * d.y + dy3 * d.y)
        x -= start.point.x * area
        y = 0.5 * y - start.point.y * area
        let moment = d.x * x + d.y * y

        let chord2Inv = 1.0 / chord2
        let unitArea = area * chord2Inv
        let mx = moment * chord2Inv * chord2Inv
        let chord = sqrt(chord2)
        let cosTh = cos(th)
        let sinTh = sin(th)

        let eval = CurveDistanceEvaluator(model: model, range: range)
        var best: FitMatch?
        for cand in quarticCubicCandidates(th0: th0, th1: th1, area: unitArea, mx: mx) {
            let c = transformUnitCubic(cand.cubic, origin: start.point, cosTh: cosTh, sinTh: sinTh, scale: chord)
            let pen = max(bumpPenalty(cand.d0), bumpPenalty(cand.d1))
            if let err2 = eval.evaluate(cubic: c, accuracy: accuracy) {
                let penalized = err2 * pen * pen
                if penalized < acc2, best.map({ penalized < $0.errorSquared }) ?? true {
                    best = FitMatch(cubic: c, errorSquared: penalized)
                }
            } else if best == nil,
                let refined = refineWithHoschekNewton(
                    cubic: c,
                    startTangent: st,
                    endTangent: et,
                    model: model,
                    range: range,
                    eval: eval,
                    accuracy: accuracy
                )
            {
                best = refined
            }
        }
        return best
    }

    private static func bumpPenalty(_ d: Double) -> Double {
        1.0 + max(0.0, d - bumpPenaltyElbow) * bumpPenaltySlope
    }

    private static func mod2Pi(_ th: Double) -> Double {
        let scaled = th / (2.0 * .pi)
        return 2.0 * .pi * (scaled - scaled.rounded())
    }
}
