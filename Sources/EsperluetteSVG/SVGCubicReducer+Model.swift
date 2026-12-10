internal import Foundation

extension SVGCubicReducer {
    static func quarticCubicCandidates(
        th0: Double,
        th1: Double,
        area: Double,
        mx: Double
    ) -> [UnitCandidate] {
        let s0 = sin(th0)
        let c0 = cos(th0)
        let s1 = sin(th1)
        let c1 = cos(th1)

        let a4 =
            -9.0 * c0
            * (((2.0 * s1 * c1 * c0 + s0 * (2.0 * c1 * c1 - 1.0)) * c0 - 2.0 * s1 * c1) * c0 - c1 * c1 * s0)
        let a3 =
            12.0
            * ((((c1 * (30.0 * area * c1 - s1) - 15.0 * area) * c0 + 2.0 * s0 - c1 * s0 * (c1 + 30.0 * area * s1)) * c0
                + c1 * (s1 - 15.0 * area * c1)) * c0 - s0 * c1 * c1)
        let a2 =
            12.0
            * ((((70.0 * mx + 15.0 * area) * s1 * s1 + c1 * (9.0 * s1 - 70.0 * c1 * mx - 5.0 * c1 * area)) * c0
                - 5.0 * s0 * s1 * (3.0 * s1 - 4.0 * c1 * (7.0 * mx + area))) * c0
                - c1 * (9.0 * s1 - 70.0 * c1 * mx - 5.0 * c1 * area))
        let a1 =
            16.0
            * (((12.0 * s0 - 5.0 * c0 * (42.0 * mx - 17.0 * area)) * s1 - 70.0 * c1 * (3.0 * mx - area) * s0
                - 75.0 * c0 * c1 * area * area) * s1 - 75.0 * c1 * c1 * area * area * s0)
        let a0 = 80.0 * s1 * (42.0 * s1 * mx - 25.0 * area * (s1 - c1 * area))

        guard let roots = solveAreaMomentRoots(a0: a0, a1: a1, a2: a2, a3: a3, a4: a4) else {
            let line = SVGGeometry.CubicSeg(
                p0: .zero,
                p1: SVGVec2(x: 1.0 / 3.0, y: 0),
                p2: SVGVec2(x: 2.0 / 3.0, y: 0),
                p3: SVGVec2(x: 1.0, y: 0)
            )
            return [UnitCandidate(cubic: line, d0: 1.0 / 3.0, d1: 1.0 / 3.0)]
        }

        let s01 = s0 * c1 + s1 * c0
        return roots.compactMap { rawD0 -> UnitCandidate? in
            guard let (d0, d1) = resolveArms(rawD0: rawD0, s0: s0, s1: s1, s01: s01, area: area),
                d0 >= 0, d1 >= 0, d0.isFinite, d1.isFinite
            else { return nil }
            let c = SVGGeometry.CubicSeg(
                p0: .zero,
                p1: SVGVec2(x: d0 * c0, y: d0 * s0),
                p2: SVGVec2(x: 1.0 - d1 * c1, y: d1 * s1),
                p3: SVGVec2(x: 1.0, y: 0)
            )
            return UnitCandidate(cubic: c, d0: d0, d1: d1)
        }
    }

    static func solveAreaMomentRoots(a0: Double, a1: Double, a2: Double, a3: Double, a4: Double) -> [Double]? {
        let eps = 1e-12
        if abs(a4) > eps {
            var roots = SVGPolySolver.solveQuarticCandidates(a: a3 / a4, b: a2 / a4, c: a1 / a4, d: a0 / a4)
            // Levien (2021–2023) & Penner (2019): include near-miss extrema d(Mx)/d(d0) = 0
            // so C-curves & Euler spirals where Mx barely misses zero still find optimal handle lengths.
            let extrema = SVGPolySolver.solveCubic(c0: a1, c1: 2.0 * a2, c2: 3.0 * a3, c3: 4.0 * a4)
            for ex in extrema where ex > 0 && ex.isFinite {
                roots.append(ex)
            }
            return roots
        }
        if abs(a3) > eps { return SVGPolySolver.solveCubic(c0: a0, c1: a1, c2: a2, c3: a3) }
        if abs(a2) > eps || abs(a1) > eps || abs(a0) > eps {
            return SVGPolySolver.solveQuadratic(c0: a0, c1: a1, c2: a2)
        }
        return nil
    }

    static func resolveArms(
        rawD0: Double,
        s0: Double,
        s1: Double,
        s01: Double,
        area: Double
    ) -> (Double, Double)? {
        if rawD0 > 0 {
            let denom = 0.5 * rawD0 * s01 - s1
            guard abs(denom) > 1e-12 else { return nil }
            let candD1 = (rawD0 * s0 - area * (10.0 / 3.0)) / denom
            if candD1 > 0 { return (rawD0, candD1) }
            guard abs(s01) > 1e-12 else { return nil }
            return (s1 / s01, 0)
        }
        guard abs(s01) > 1e-12 else { return nil }
        return (0, s0 / s01)
    }

    static func tryFitLine(
        model: SmoothRunModel,
        range: Range<Double>,
        start: SVGVec2,
        end: SVGVec2,
        acc2: Double
    ) -> FitMatch? {
        let count = 7
        let dt = (range.upperBound - range.lowerBound) / Double(count + 1)
        let d = end - start
        let len2 = d.lengthSquared
        var maxErr2 = 0.0
        for i in 1 ... count {
            let p = model.sample(range.lowerBound + Double(i) * dt).point
            let t = len2 > 0 ? max(0.0, min(1.0, (p - start).dot(d) / len2)) : 0.0
            let e2 = p.distanceSquared(to: start + d * t)
            if e2 > acc2 { return nil }
            if e2 > maxErr2 { maxErr2 = e2 }
        }
        let c = SVGGeometry.CubicSeg(
            p0: start,
            p1: start.lerp(end, t: 1.0 / 3.0),
            p2: end.lerp(start, t: 1.0 / 3.0),
            p3: end
        )
        return FitMatch(cubic: c, errorSquared: maxErr2)
    }

    static func transformUnitCubic(
        _ c: SVGGeometry.CubicSeg,
        origin: SVGVec2,
        cosTh: Double,
        sinTh: Double,
        scale: Double
    ) -> SVGGeometry.CubicSeg {
        func map(_ p: SVGVec2) -> SVGVec2 {
            SVGVec2(
                x: origin.x + scale * (p.x * cosTh - p.y * sinTh),
                y: origin.y + scale * (p.x * sinTh + p.y * cosTh)
            )
        }
        return SVGGeometry.CubicSeg(p0: map(c.p0), p1: map(c.p1), p2: map(c.p2), p3: map(c.p3))
    }

    /// Backing model for a smooth cubic run with SIMD-computed `O(1)` Green's theorem prefix sums.
    struct SmoothRunModel {
        let cubics: [SVGGeometry.CubicSeg]
        let prefix: SVGCubicMomentPrefix
        let backend: SVGKernelBackend

        struct Sample {
            let point: SVGVec2
            let tangent: SVGVec2?
        }

        struct Moments {
            let area: Double
            let mx: Double
            let my: Double
        }

        init(cubics: [SVGGeometry.CubicSeg], backend: SVGKernelBackend) {
            self.cubics = cubics
            self.backend = backend
            var soa = SVGCubicSoA(capacity: cubics.count)
            for c in cubics {
                soa.append(p0: c.p0, p1: c.p1, p2: c.p2, p3: c.p3)
            }
            self.prefix = SVGKernelDispatch.cubicMomentPrefix(soa, backend: backend)
        }

        func sample(_ t: Double) -> Sample {
            let scaled = t * Double(cubics.count)
            let rawIdx = Int(floor(scaled))
            let idx = max(0, min(cubics.count - 1, rawIdx))
            let localT = rawIdx >= cubics.count ? 1.0 : max(0.0, min(1.0, scaled - Double(idx)))
            let c = cubics[idx]
            let p = c.eval(localT)
            let d = c.deriv(localT)
            let fallback = localT < 0.5 ? (c.startTangent() ?? .zero) : (c.endTangent() ?? .zero)
            let tan = SVGGeometry.firstNonZero([d, fallback])
            return Sample(point: p, tangent: tan)
        }

        func moments(over range: Range<Double>) -> Moments {
            let n = Double(cubics.count)
            let s0 = range.lowerBound * n
            let s1 = range.upperBound * n
            let i0 = max(0, min(cubics.count - 1, Int(floor(s0))))
            let i1 = max(0, min(cubics.count, Int(floor(s1))))
            let t0 = s0 - Double(i0)
            let t1 = i1 < cubics.count ? (s1 - Double(i1)) : 0.0

            if i0 == i1 {
                return singleMoment(cubics[i0].subsegment(t0 ..< t1))
            }
            let mStart = singleMoment(cubics[i0].subsegment(t0 ..< 1.0))
            let mEnd =
                (i1 < cubics.count && t1 > 0)
                ? singleMoment(cubics[i1].subsegment(0.0 ..< t1))
                : Moments(area: 0, mx: 0, my: 0)
            var a = mStart.area + mEnd.area
            var mx = mStart.mx + mEnd.mx
            var my = mStart.my + mEnd.my
            if i1 > i0 + 1 {
                a += prefix.area[i1 - 1] - prefix.area[i0]
                mx += prefix.mx[i1 - 1] - prefix.mx[i0]
                my += prefix.my[i1 - 1] - prefix.my[i0]
            }
            return Moments(area: a, mx: mx, my: my)
        }

        private func singleMoment(_ c: SVGGeometry.CubicSeg) -> Moments {
            var soa = SVGCubicSoA(capacity: 1)
            soa.append(p0: c.p0, p1: c.p1, p2: c.p2, p3: c.p3)
            let p = SVGKernelDispatch.cubicMomentPrefix(soa, backend: backend)
            return Moments(area: p.area[0], mx: p.mx[0], my: p.my[0])
        }
    }

    /// Tiller–Hanson normal-ray + "spicy" high-curvature arc-length error checker.
    struct CurveDistanceEvaluator {
        let samples: [SmoothRunModel.Sample]
        let spicy: Bool
        let backend: SVGKernelBackend

        init(model: SmoothRunModel, range: Range<Double>) {
            self.backend = model.backend
            let n = SVGCubicReducer.sampleCount
            let step = (range.upperBound - range.lowerBound) / Double(n + 1)
            var list: [SmoothRunModel.Sample] = []
            list.reserveCapacity(n)
            var lastTan: SVGVec2?
            var isSpicy = false
            for i in 0 ... (n + 1) {
                let s = model.sample(range.lowerBound + Double(i) * step)
                if let prev = lastTan, let cur = s.tangent {
                    if abs(cur.cross(prev)) > 0.2 * abs(cur.dot(prev)) { isSpicy = true }
                }
                lastTan = s.tangent
                if i > 0 && i <= n { list.append(s) }
            }
            self.samples = list
            self.spicy = isSpicy
        }

        func evaluate(cubic c: SVGGeometry.CubicSeg, accuracy: Double) -> Double? {
            let acc2 = accuracy * accuracy
            guard let rayErr2 = evalNormalRays(cubic: c, acc2: acc2) else { return nil }
            if !spicy { return rayErr2 }
            let ts = (1 ... samples.count).map { Double($0) / Double(samples.count + 1) }
            let pts = SVGKernelDispatch.evalCubicBatch(
                p0: c.p0,
                p1: c.p1,
                p2: c.p2,
                p3: c.p3,
                ts: ts,
                backend: backend
            )
            var maxErr2 = rayErr2
            for idx in 0 ..< samples.count {
                let candPt = SVGVec2(x: pts.xs[idx], y: pts.ys[idx])
                var nearest = Double.infinity
                for s in samples {
                    let d2 = candPt.distanceSquared(to: s.point)
                    if d2 < nearest { nearest = d2 }
                }
                if nearest > acc2 * 2.25 { return nil }
                if nearest > maxErr2 { maxErr2 = min(acc2, nearest) }
            }
            return maxErr2
        }

        private func evalNormalRays(cubic c: SVGGeometry.CubicSeg, acc2: Double) -> Double? {
            let p1 = 3.0 * (c.p1 - c.p0)
            let p2 = 3.0 * c.p2 - 6.0 * c.p1 + 3.0 * c.p0
            let p3 = (c.p3 - c.p0) - 3.0 * (c.p2 - c.p1)
            var maxErr2 = 0.0
            for s in samples {
                guard let tan = s.tangent else { continue }
                let c0 = (c.p0 - s.point).dot(tan)
                let c1 = p1.dot(tan)
                let c2 = p2.dot(tan)
                let c3 = p3.dot(tan)
                var best = acc2 + 1.0
                for t in SVGPolySolver.solveCubic(c0: c0, c1: c1, c2: c2, c3: c3) where t >= 0 && t <= 1 {
                    let e2 = s.point.distanceSquared(to: c.eval(t))
                    if e2 < best { best = e2 }
                }
                if best > acc2 { return nil }
                if best > maxErr2 { maxErr2 = best }
            }
            return maxErr2
        }
    }
}
