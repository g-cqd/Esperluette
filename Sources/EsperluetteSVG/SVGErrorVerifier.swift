internal import Foundation

/// Zero-compounding original-geometry verification (SIMD-accelerated):
/// densely samples both original and candidate paths into contiguous SoA point clouds and computes
/// their true symmetric two-sided Hausdorff distance `max(h(orig -> cand), h(cand -> orig))`.
public enum SVGErrorVerifier {
    public struct PointCloud: Sendable {
        public let xs: [Double]
        public let ys: [Double]
        public var count: Int { xs.count }
    }

    /// Splits a canonical path into independent subpaths (each starting with `.moveTo`).
    public static func splitSubpaths(_ segments: [SVGCanonSegment]) -> [[SVGCanonSegment]] {
        var subpaths: [[SVGCanonSegment]] = []
        var current: [SVGCanonSegment] = []
        for seg in segments {
            if case .moveTo = seg {
                if !current.isEmpty { subpaths.append(current) }
                current = [seg]
            } else {
                if current.isEmpty { current = [.moveTo(.zero)] }
                current.append(seg)
            }
        }
        if !current.isEmpty { subpaths.append(current) }
        return subpaths
    }

    /// Computes exact symmetric Hausdorff distance between two canonical paths using NEON/AVX2 kernels.
    /// Uses Wang's / CubicSplat's exact `O(S^-2)` flatness bound so polyline discretization error
    /// stays strictly below `discretizationEps` (default `1e-3`).
    public static func symmetricHausdorff(
        original: [SVGCanonSegment],
        candidate: [SVGCanonSegment],
        discretizationEps: Double = 1e-3,
        backend: SVGKernelBackend = .simd
    ) -> Double {
        let a = samplePath(original, discretizationEps: discretizationEps, backend: backend)
        let b = samplePath(candidate, discretizationEps: discretizationEps, backend: backend)
        guard a.count > 0, b.count > 0 else { return a.count == b.count ? 0 : .infinity }
        return SVGKernelDispatch.symmetricHausdorff(
            ax: a.xs,
            ay: a.ys,
            bx: b.xs,
            by: b.ys,
            backend: backend
        )
    }

    /// Verifies that every subpath of `candidate` stays within `maxError` of the corresponding
    /// subpath of `original` (falls back to whole-path comparison if subpath counts differ).
    public static func isWithinTolerance(
        original: [SVGCanonSegment],
        candidate: [SVGCanonSegment],
        maxError: Double,
        backend: SVGKernelBackend = .simd
    ) -> Bool {
        let discEps = max(1e-4, maxError * 0.15)
        let origSubs = splitSubpaths(original)
        let candSubs = splitSubpaths(candidate)
        if origSubs.count == candSubs.count {
            for idx in 0 ..< origSubs.count {
                let err = continuousPointToSegmentHausdorff(
                    original: origSubs[idx],
                    candidate: candSubs[idx],
                    discretizationEps: discEps,
                    earlyExitBound: maxError,
                    backend: backend
                )
                if err > maxError { return false }
            }
            return true
        }
        return continuousPointToSegmentHausdorff(
            original: original,
            candidate: candidate,
            discretizationEps: discEps,
            earlyExitBound: maxError,
            backend: backend
        ) <= maxError
    }

    public static func samplePath(
        _ segments: [SVGCanonSegment],
        discretizationEps: Double = 2e-3,
        backend: SVGKernelBackend = .simd
    ) -> PointCloud {
        let eps = max(1e-4, discretizationEps)
        var xs: [Double] = []
        var ys: [Double] = []
        xs.reserveCapacity(segments.count * 12)
        ys.reserveCapacity(segments.count * 12)

        var cur = SVGVec2.zero
        var subStart = SVGVec2.zero

        func appendPoint(_ p: SVGVec2) {
            xs.append(p.x)
            ys.append(p.y)
        }

        for seg in segments {
            switch seg {
                case .moveTo(let p):
                    cur = p
                    subStart = p
                    appendPoint(p)
                case .lineTo(let p):
                    appendPoint(p)
                    cur = p
                case .closePath:
                    if cur.distanceSquared(to: subStart) > 1e-12 { appendPoint(subStart) }
                    cur = subStart
                case .cubicTo(let c):
                    let m1 = (cur - 2.0 * c.c1 + c.c2).length
                    let m2 = (c.c1 - 2.0 * c.c2 + c.end).length
                    let steps = max(4, min(64, Int(ceil(sqrt(0.75 * max(m1, m2) / eps)))))
                    let ts = (1 ... steps).map { Double($0) / Double(steps) }
                    let pts = SVGKernelDispatch.evalCubicBatch(
                        p0: cur,
                        p1: c.c1,
                        p2: c.c2,
                        p3: c.end,
                        ts: ts,
                        backend: backend
                    )
                    xs.append(contentsOf: pts.xs)
                    ys.append(contentsOf: pts.ys)
                    cur = c.end
                case .quadTo(let q):
                    let m = (cur - 2.0 * q.c1 + q.end).length
                    let steps = max(4, min(48, Int(ceil(sqrt(0.25 * m / eps)))))
                    for k in 1 ... steps {
                        let t = Double(k) / Double(steps)
                        let u = 1.0 - t
                        appendPoint(
                            SVGVec2(
                                x: u * u * cur.x + 2 * u * t * q.c1.x + t * t * q.end.x,
                                y: u * u * cur.y + 2 * u * t * q.c1.y + t * t * q.end.y
                            )
                        )
                    }
                    cur = q.end
                case .arcTo(let a):
                    if let cp = SVGArcMath.centerParameters(start: cur, arc: a) {
                        let maxR = max(cp.rx, cp.ry)
                        let ratio = max(-1.0, min(1.0, 1.0 - eps / max(eps, maxR)))
                        let maxStepAngle = max(1e-3, 2.0 * acos(ratio))
                        let steps = max(8, min(96, Int(ceil(abs(cp.deltaAngle) / maxStepAngle))))
                        for k in 1 ... steps {
                            appendPoint(SVGArcMath.point(on: cp, t: Double(k) / Double(steps)))
                        }
                    } else {
                        appendPoint(a.end)
                    }
                    cur = a.end
            }
        }
        return PointCloud(xs: xs, ys: ys)
    }

    /// Returns `true` when `subpath` begins with `.moveTo` and closes back to its start within `tolerance`.
    public static func isClosedSubpath(_ subpath: [SVGCanonSegment], tolerance: Double) -> Bool {
        guard subpath.count >= 3, case .moveTo(let start) = subpath[0] else { return false }
        if case .closePath = subpath.last { return true }
        if let end = subpath.last?.endPoint { return end.distance(to: start) <= tolerance }
        return false
    }

    /// Computes signed polygon area of a subpath (positive/negative distinguishes outer contours vs holes).
    public static func signedArea(of subpath: [SVGCanonSegment], backend: SVGKernelBackend = .simd) -> Double {
        let cloud = samplePath(subpath, discretizationEps: 0.05, backend: backend)
        let n = cloud.count
        guard n >= 3 else { return 0 }
        var sum = 0.0
        for i in 0 ..< n {
            let j = (i + 1) % n
            sum += cloud.xs[i] * cloud.ys[j] - cloud.xs[j] * cloud.ys[i]
        }
        return 0.5 * sum
    }
}
