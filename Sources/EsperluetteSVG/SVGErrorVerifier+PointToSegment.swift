internal import Foundation

extension SVGErrorVerifier {
    /// Computes exact symmetric continuous **point-to-segment** Hausdorff distance between two
    /// canonical paths using division-free SIMD (`esp_svg_directed_p2s_sq`) for small/medium curves
    /// and a 2D uniform spatial grid with expanding-ring search + branch-and-bound early exit for
    /// dense curves.
    public static func continuousPointToSegmentHausdorff(
        original: [SVGCanonSegment],
        candidate: [SVGCanonSegment],
        discretizationEps: Double = 1e-3,
        earlyExitBound: Double = .infinity,
        backend: SVGKernelBackend = .simd
    ) -> Double {
        let sampled = (
            orig: samplePath(original, discretizationEps: discretizationEps, backend: backend),
            cand: samplePath(candidate, discretizationEps: discretizationEps, backend: backend)
        )
        if sampled.orig.count == 0 || sampled.cand.count == 0 {
            return sampled.orig.count == sampled.cand.count ? 0 : .infinity
        }
        let boundSq = earlyExitBound.isFinite ? earlyExitBound * earlyExitBound : .infinity
        let forwardSq = directedPointToSegmentHausdorffSq(
            from: sampled.orig,
            toPolyline: sampled.cand,
            earlyExitSq: boundSq,
            backend: backend
        )
        if forwardSq > boundSq { return sqrt(forwardSq) }
        let backwardSq = directedPointToSegmentHausdorffSq(
            from: sampled.cand,
            toPolyline: sampled.orig,
            earlyExitSq: boundSq,
            backend: backend
        )
        return sqrt(max(forwardSq, backwardSq))
    }

    private struct Segment2D {
        let ax: Double
        let ay: Double
        let bx: Double
        let by: Double
        let minX: Double
        let maxX: Double
        let minY: Double
        let maxY: Double
    }

    private struct SpatialSegmentGrid {
        let segs: [Segment2D]
        let minX: Double
        let minY: Double
        let cellW: Double
        let cellH: Double
        let cellMinSide: Double
        let gridDim: Int
        let cells: [[Int]]

        init(segments: [Segment2D]) {
            self.segs = segments
            var xLo = Double.infinity
            var yLo = Double.infinity
            var xHi = -Double.infinity
            var yHi = -Double.infinity
            for s in segments {
                if s.minX < xLo { xLo = s.minX }
                if s.maxX > xHi { xHi = s.maxX }
                if s.minY < yLo { yLo = s.minY }
                if s.maxY > yHi { yHi = s.maxY }
            }
            let dim = max(4, min(64, Int(sqrt(Double(segments.count)))))
            let cw = max(1e-6, xHi - xLo) / Double(dim)
            let ch = max(1e-6, yHi - yLo) / Double(dim)
            var buckets = [[Int]](repeating: [], count: dim * dim)
            for (idx, s) in segments.enumerated() {
                let cx0 = min(dim - 1, max(0, Int((s.minX - xLo) / cw)))
                let cx1 = min(dim - 1, max(0, Int((s.maxX - xLo) / cw)))
                let cy0 = min(dim - 1, max(0, Int((s.minY - yLo) / ch)))
                let cy1 = min(dim - 1, max(0, Int((s.maxY - yLo) / ch)))
                for cy in cy0 ... cy1 {
                    let row = cy * dim
                    for cx in cx0 ... cx1 { buckets[row + cx].append(idx) }
                }
            }
            self.minX = xLo
            self.minY = yLo
            self.cellW = cw
            self.cellH = ch
            self.cellMinSide = min(cw, ch)
            self.gridDim = dim
            self.cells = buckets
        }

        func minDistSquared(px: Double, py: Double) -> Double {
            let gx = min(gridDim - 1, max(0, Int((px - minX) / cellW)))
            let gy = min(gridDim - 1, max(0, Int((py - minY) / cellH)))
            var bestSq = Double.infinity
            for ring in 0 ..< gridDim {
                if ring > 0 {
                    let ringMin = Double(ring - 1) * cellMinSide
                    if ringMin * ringMin >= bestSq { break }
                }
                scanRing(ring, gx: gx, gy: gy, px: px, py: py, bestSq: &bestSq)
            }
            return bestSq
        }

        // swiftlint:disable:next function_parameter_count
        private func scanRing(_ ring: Int, gx: Int, gy: Int, px: Double, py: Double, bestSq: inout Double) {
            let x0 = max(0, gx - ring)
            let x1 = min(gridDim - 1, gx + ring)
            let y0 = max(0, gy - ring)
            let y1 = min(gridDim - 1, gy + ring)
            for cy in y0 ... y1 {
                let row = cy * gridDim
                for cx in x0 ... x1 {
                    if ring > 0 && cx > x0 && cx < x1 && cy > y0 && cy < y1 { continue }
                    for sIdx in cells[row + cx] {
                        let s = segs[sIdx]
                        if aabbDistSq(px: px, py: py, s: s) >= bestSq { continue }
                        let dSq = pointToSegmentDistSq(px: px, py: py, s: s)
                        if dSq < bestSq { bestSq = dSq }
                    }
                }
            }
        }
    }

    private static func directedPointToSegmentHausdorffSq(
        from query: PointCloud,
        toPolyline target: PointCloud,
        earlyExitSq: Double,
        backend: SVGKernelBackend
    ) -> Double {
        let m = target.count
        let ns = max(1, m - 1)
        if ns < 128 {
            return directedSIMDSquared(
                from: query,
                toPolyline: target,
                segCount: ns,
                earlyExitSq: earlyExitSq,
                backend: backend
            )
        }
        var segs: [Segment2D] = []
        segs.reserveCapacity(ns)
        for i in 0 ..< ns {
            let ax = target.xs[i]
            let ay = target.ys[i]
            let bx = target.xs[i + 1]
            let by = target.ys[i + 1]
            segs.append(
                Segment2D(
                    ax: ax,
                    ay: ay,
                    bx: bx,
                    by: by,
                    minX: min(ax, bx),
                    maxX: max(ax, bx),
                    minY: min(ay, by),
                    maxY: max(ay, by)
                )
            )
        }
        let grid = SpatialSegmentGrid(segments: segs)
        var maxMinSq = 0.0
        for i in 0 ..< query.count {
            let bestSq = grid.minDistSquared(px: query.xs[i], py: query.ys[i])
            if bestSq > maxMinSq {
                maxMinSq = bestSq
                if maxMinSq > earlyExitSq { return maxMinSq }
            }
        }
        return maxMinSq
    }

    private static func directedSIMDSquared(
        from query: PointCloud,
        toPolyline target: PointCloud,
        segCount ns: Int,
        earlyExitSq: Double,
        backend: SVGKernelBackend
    ) -> Double {
        var sx = [Double](repeating: 0, count: ns)
        var sy = [Double](repeating: 0, count: ns)
        var dx = [Double](repeating: 0, count: ns)
        var dy = [Double](repeating: 0, count: ns)
        var inv = [Double](repeating: 0, count: ns)
        if target.count >= 2 {
            for j in 0 ..< ns {
                let x0 = target.xs[j]
                let y0 = target.ys[j]
                let ddx = target.xs[j + 1] - x0
                let ddy = target.ys[j + 1] - y0
                let len2 = ddx * ddx + ddy * ddy
                sx[j] = x0
                sy[j] = y0
                dx[j] = ddx
                dy[j] = ddy
                inv[j] = len2 > 1e-24 ? (1.0 / len2) : 0.0
            }
        } else {
            sx[0] = target.xs[0]
            sy[0] = target.ys[0]
        }
        return SVGKernelDispatch.directedPointToSegmentsSquared(
            queryXs: query.xs,
            queryYs: query.ys,
            segStartXs: sx,
            segStartYs: sy,
            segDXs: dx,
            segDYs: dy,
            segInvLenSq: inv,
            earlyExitSquared: earlyExitSq,
            backend: backend
        )
    }

    @inline(__always)
    private static func aabbDistSq(px: Double, py: Double, s: Segment2D) -> Double {
        let dx = px < s.minX ? (s.minX - px) : (px > s.maxX ? (px - s.maxX) : 0.0)
        let dy = py < s.minY ? (s.minY - py) : (py > s.maxY ? (py - s.maxY) : 0.0)
        return dx * dx + dy * dy
    }

    @inline(__always)
    private static func pointToSegmentDistSq(px: Double, py: Double, s: Segment2D) -> Double {
        let vx = s.bx - s.ax
        let vy = s.by - s.ay
        let lenSq = vx * vx + vy * vy
        if lenSq <= 1e-24 {
            let dx = px - s.ax
            let dy = py - s.ay
            return dx * dx + dy * dy
        }
        let t = min(1.0, max(0.0, ((px - s.ax) * vx + (py - s.ay) * vy) / lenSq))
        let dx = px - (s.ax + t * vx)
        let dy = py - (s.ay + t * vy)
        return dx * dx + dy * dy
    }
}
