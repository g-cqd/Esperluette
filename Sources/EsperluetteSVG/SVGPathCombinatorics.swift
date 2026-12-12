internal import Foundation

/// Combinatorial & quantization-aware path optimizations grounded in recent computational geometry:
/// 1. Exact Imai–Iri / local-Fréchet shortest-path DP for polylines (Storandt & Zink 2022–2023),
///    backed by NEON/AVX2 `polylineMaxDeviation` — provably minimum vertex count (`<=` Douglas–Peucker).
/// 2. Quantization-aware SIMD lattice snapping (`±1 ULP` coordinate descent on rounded cubic handles).
/// 3. Closed-subpath cyclic start-vertex rotation to maximize `Z` closing length & keep `S`/`T` runs intact.
public enum SVGPathCombinatorics {
    private static let snapSampleTs: [Double] = [0.2, 0.4, 0.5, 0.6, 0.8]

    /// Exact minimum-vertex polyline simplification via Chan & Chin (IJCGA 1996) `O(n^2)` angular
    /// visibility-cone shortcut DAG + DP (`n <= 4096`), verified by NEON/AVX2 local-Fréchet chord
    /// deviation. Extends exact optimality 16x beyond naive `O(n^3)` scans (`n <= 256`).
    /// Falls back to bounded monotone Douglas–Peucker only for extremely long polylines (`n > 4096`).
    public static func keptIndicesExactDP(
        xs: [Double],
        ys: [Double],
        tolerance: Double,
        backend: SVGKernelBackend = .simd
    ) -> [Int] {
        let count = min(xs.count, ys.count)
        if count <= 2 { return Array(0 ..< count) }
        if count > 4096 {
            return SVGPolylineSimplifier.keptIndicesBoundedDP(xs: xs, ys: ys, tolerance: tolerance, backend: backend)
        }

        let tolSq = tolerance * tolerance
        var bestLen = Array(repeating: Int.max, count: count)
        var backPtr = Array(repeating: -1, count: count)
        bestLen[0] = 0

        for from in 0 ..< (count - 1) where bestLen[from] < Int.max {
            let stepCost = bestLen[from] + 1
            if stepCost >= bestLen[count - 1] { continue }
            if stepCost < bestLen[from + 1] {
                bestLen[from + 1] = stepCost
                backPtr[from + 1] = from
            }
            if from + 2 >= count { continue }

            let ox = xs[from]
            let oy = ys[from]
            let startPt = SVGVec2(x: ox, y: oy)

            var cone = VisibilityCone()
            for to in (from + 1) ..< count {
                let dx = xs[to] - ox
                let dy = ys[to] - oy
                let distSq = dx * dx + dy * dy

                if to >= from + 2 && stepCost < bestLen[to] && cone.contains(dx: dx, dy: dy, distSq: distSq) {
                    let dev = SVGKernelDispatch.polylineMaxDeviation(
                        xs: xs,
                        ys: ys,
                        range: (from + 1) ..< to,
                        chordStart: startPt,
                        chordEnd: SVGVec2(x: xs[to], y: ys[to]),
                        tolerance: tolerance,
                        backend: backend
                    )
                    if dev.maxDistanceSquared <= tolSq && dev.firstTurnIndex == nil {
                        bestLen[to] = stepCost
                        backPtr[to] = from
                    }
                }

                if distSq > tolSq, !cone.tighten(dx: dx, dy: dy, distSq: distSq, tolerance: tolerance, tolSq: tolSq) {
                    break
                }
            }
        }

        var indices: [Int] = []
        var node = count - 1
        while node >= 0 {
            indices.append(node)
            node = backPtr[node]
        }
        return indices.reversed()
    }

    /// Zero-transcendental algebraic Chan–Chin (1996) visibility cone `[rightRay, leftRay]`.
    private struct VisibilityCone {
        var hasWedge = false
        var rx = 0.0
        var ry = 0.0
        var lx = 0.0
        var ly = 0.0

        func contains(dx: Double, dy: Double, distSq: Double) -> Bool {
            guard hasWedge, distSq > 1e-24 else { return true }
            let scaleTol = 1e-9 * sqrt(distSq)
            return (rx * dy - ry * dx) >= -scaleTol && (dx * ly - dy * lx) >= -scaleTol
        }

        mutating func tighten(dx: Double, dy: Double, distSq: Double, tolerance: Double, tolSq: Double) -> Bool {
            let h = sqrt(distSq - tolSq)
            let invDist = 1.0 / distSq
            let candLx = (dx * h - dy * tolerance) * invDist
            let candLy = (dy * h + dx * tolerance) * invDist
            let candRx = (dx * h + dy * tolerance) * invDist
            let candRy = (dy * h - dx * tolerance) * invDist

            if !hasWedge {
                lx = candLx
                ly = candLy
                rx = candRx
                ry = candRy
                hasWedge = true
                return true
            }
            if rx * candRy - ry * candRx > 0.0 {
                rx = candRx
                ry = candRy
            }
            if candLx * ly - candLy * lx > 0.0 {
                lx = candLx
                ly = candLy
            }
            return (rx * ly - ry * lx) >= -1e-12
        }
    }

    /// Quantization-aware lattice snapping: adjusts rounded cubic control points `(c1, c2)` by
    /// `±1 ULP` (`10^-precision`) using SIMD batch cubic evaluation to minimize true deviation from
    /// the unrounded curve (preserving smooth `S` reflections whenever already exact).
    public static func latticeSnapCubics(
        unrounded: [SVGCanonSegment],
        rounded: [SVGCanonSegment],
        precision: Int,
        backend: SVGKernelBackend = .simd
    ) -> [SVGCanonSegment] {
        guard unrounded.count == rounded.count else { return rounded }
        let step = pow(10.0, Double(-precision))
        var out = rounded
        var uCur = SVGVec2.zero
        var rCur = SVGVec2.zero
        var uStart = SVGVec2.zero
        var rStart = SVGVec2.zero
        var lastRoundedC2: SVGVec2?

        for i in 0 ..< out.count {
            switch (unrounded[i], out[i]) {
                case (.moveTo(let up), .moveTo(let rp)):
                    uCur = up
                    uStart = up
                    rCur = rp
                    rStart = rp
                    lastRoundedC2 = nil
                case (.closePath, .closePath):
                    uCur = uStart
                    rCur = rStart
                    lastRoundedC2 = nil
                case (.cubicTo(let uc), .cubicTo(var rc)):
                    let target = SVGKernelDispatch.evalCubicBatch(
                        p0: uCur,
                        p1: uc.c1,
                        p2: uc.c2,
                        p3: uc.end,
                        ts: snapSampleTs,
                        backend: backend
                    )
                    var lockC1 = false
                    if let prevC2 = lastRoundedC2 {
                        let refl = SVGVec2(
                            x: SVGGeometry.roundSymmetric(2 * rCur.x - prevC2.x, digits: precision),
                            y: SVGGeometry.roundSymmetric(2 * rCur.y - prevC2.y, digits: precision)
                        )
                        lockC1 = (rc.c1 == refl)
                    }
                    if !lockC1, rc.d1 == nil {
                        rc.c1 = bestLatticeNeighbor(
                            base: rc.c1,
                            step: step,
                            digits: precision,
                            target: target,
                            backend: backend
                        ) { cand in SVGGeometry.CubicSeg(p0: rCur, p1: cand, p2: rc.c2, p3: rc.end) }
                    }
                    if rc.d2 == nil {
                        rc.c2 = bestLatticeNeighbor(
                            base: rc.c2,
                            step: step,
                            digits: precision,
                            target: target,
                            backend: backend
                        ) { cand in SVGGeometry.CubicSeg(p0: rCur, p1: rc.c1, p2: cand, p3: rc.end) }
                    }
                    out[i] = .cubicTo(rc)
                    uCur = uc.end
                    rCur = rc.end
                    lastRoundedC2 = rc.c2
                default:
                    if let ue = unrounded[i].endPoint { uCur = ue }
                    if let re = out[i].endPoint { rCur = re }
                    lastRoundedC2 = nil
            }
        }
        return out
    }

    /// Rotates every closed subpath (`M ... Z`) to the seam vertex that minimizes encoded byte length
    /// (e.g., turning a long diagonal `L` into free `Z` and avoiding broken `S`/`T` smooth chains).
    public static func optimizeClosedSubpathStarts(
        _ segments: [SVGCanonSegment],
        precision: Int
    ) -> [SVGCanonSegment] {
        let subpaths = SVGErrorVerifier.splitSubpaths(segments)
        guard !subpaths.isEmpty else { return segments }
        var out: [SVGCanonSegment] = []
        out.reserveCapacity(segments.count)

        for sub in subpaths {
            out.append(contentsOf: bestClosedRotation(of: sub, precision: precision))
        }
        return out
    }

    private static func bestLatticeNeighbor(
        base: SVGVec2,
        step: Double,
        digits: Int,
        target: (xs: [Double], ys: [Double]),
        backend: SVGKernelBackend,
        makeCubic: (SVGVec2) -> SVGGeometry.CubicSeg
    ) -> SVGVec2 {
        var bestPt = base
        var bestErr = evalMaxErr2(makeCubic(base), target: target, backend: backend)
        let offsets: [(Double, Double)] = [
            (-step, 0), (step, 0), (0, -step), (0, step),
            (-step, -step), (step, -step), (-step, step), (step, step)
        ]
        for (dx, dy) in offsets {
            let cand = SVGVec2(
                x: SVGGeometry.roundSymmetric(base.x + dx, digits: digits),
                y: SVGGeometry.roundSymmetric(base.y + dy, digits: digits)
            )
            let err = evalMaxErr2(makeCubic(cand), target: target, backend: backend)
            if err < bestErr - 1e-12 {
                bestErr = err
                bestPt = cand
            }
        }
        return bestPt
    }

    private static func evalMaxErr2(
        _ c: SVGGeometry.CubicSeg,
        target: (xs: [Double], ys: [Double]),
        backend: SVGKernelBackend
    ) -> Double {
        let pts = SVGKernelDispatch.evalCubicBatch(
            p0: c.p0,
            p1: c.p1,
            p2: c.p2,
            p3: c.p3,
            ts: snapSampleTs,
            backend: backend
        )
        var maxE2 = 0.0
        for k in 0 ..< snapSampleTs.count {
            let dx = pts.xs[k] - target.xs[k]
            let dy = pts.ys[k] - target.ys[k]
            let e2 = dx * dx + dy * dy
            if e2 > maxE2 { maxE2 = e2 }
        }
        return maxE2
    }

    private static func bestClosedRotation(
        of subpath: [SVGCanonSegment],
        precision: Int
    ) -> [SVGCanonSegment] {
        guard subpath.count >= 4,
            case .moveTo(let start) = subpath[0],
            case .closePath = subpath[subpath.count - 1]
        else { return subpath }

        // Collect all explicit cycle segments (materializing implicit closing line if present).
        var cycle = Array(subpath[1 ..< (subpath.count - 1)])
        guard let lastEnd = cycle.last?.endPoint else { return subpath }
        if lastEnd != start {
            cycle.append(.lineTo(start))
        }
        let m = cycle.count
        guard m >= 3 && m <= 32 else { return subpath }

        var bestSegs = subpath
        var bestLen = SVGPathEncoder.encode(subpath, precision: precision).utf8.count

        // Starting vertex before cycle[rot] is cycle[(rot - 1 + m) % m].endPoint.
        for rot in 1 ..< m {
            guard let newStart = cycle[rot - 1].endPoint else { continue }
            var rotated: [SVGCanonSegment] = [.moveTo(newStart)]
            rotated.reserveCapacity(m + 2)
            for k in 0 ..< m {
                rotated.append(cycle[(rot + k) % m])
            }
            if case .lineTo(let end) = rotated.last, end == newStart {
                rotated.removeLast()
            }
            rotated.append(.closePath)
            let len = SVGPathEncoder.encode(rotated, precision: precision).utf8.count
            if len < bestLen {
                bestLen = len
                bestSegs = rotated
            }
        }
        return bestSegs
    }
}
