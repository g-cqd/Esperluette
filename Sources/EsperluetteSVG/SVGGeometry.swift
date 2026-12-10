internal import Foundation

/// Core analytic curve geometry, tangent continuity checks, bounding boxes, and scale-relative precision.
public enum SVGGeometry {
    /// Half a degree in radians: largest tangent turn any rewrite may cause at a segment endpoint (`SVGD.js`).
    public static let maxTangentTurn: Double = .pi / 360.0

    public struct CubicSeg: Sendable, Hashable {
        public let p0: SVGVec2
        public let p1: SVGVec2
        public let p2: SVGVec2
        public let p3: SVGVec2

        public init(p0: SVGVec2, p1: SVGVec2, p2: SVGVec2, p3: SVGVec2) {
            self.p0 = p0
            self.p1 = p1
            self.p2 = p2
            self.p3 = p3
        }

        public func eval(_ t: Double) -> SVGVec2 {
            let u = 1.0 - t
            let u2 = u * u
            let t2 = t * t
            let w0 = u2 * u
            let w1 = 3.0 * u2 * t
            let w2 = 3.0 * u * t2
            let w3 = t2 * t
            return SVGVec2(
                x: w0 * p0.x + w1 * p1.x + w2 * p2.x + w3 * p3.x,
                y: w0 * p0.y + w1 * p1.y + w2 * p2.y + w3 * p3.y
            )
        }

        public func deriv(_ t: Double) -> SVGVec2 {
            let u = 1.0 - t
            let a = 3.0 * u * u
            let b = 6.0 * u * t
            let c = 3.0 * t * t
            return SVGVec2(
                x: a * (p1.x - p0.x) + b * (p2.x - p1.x) + c * (p3.x - p2.x),
                y: a * (p1.y - p0.y) + b * (p2.y - p1.y) + c * (p3.y - p2.y)
            )
        }

        public func subsegment(_ range: Range<Double>) -> CubicSeg {
            let t0 = range.lowerBound
            let t1 = range.upperBound
            let q0 = eval(t0)
            let q3 = eval(t1)
            let scale = (t1 - t0) / 3.0
            let q1 = q0 + deriv(t0) * scale
            let q2 = q3 - deriv(t1) * scale
            return CubicSeg(p0: q0, p1: q1, p2: q2, p3: q3)
        }

        public func startTangent() -> SVGVec2? {
            SVGGeometry.firstNonZero([p1 - p0, p2 - p0, p3 - p0])
        }

        public func endTangent() -> SVGVec2? {
            SVGGeometry.firstNonZero([p3 - p2, p3 - p1, p3 - p0])
        }

        /// Exact 8-point Gauss-Legendre arc length approximation over `[0, 1]`.
        public func approxArcLength() -> Double {
            var sum = 0.0
            for idx in 0 ..< Self.gl8Nodes.count {
                let t = 0.5 * (Self.gl8Nodes[idx] + 1.0)
                sum += Self.gl8Weights[idx] * deriv(t).length
            }
            return 0.5 * sum
        }

        private static let gl8Nodes: [Double] = [
            -0.9602898564975363, -0.7966664774136267, -0.5255324099163290, -0.1834346424956498,
            0.1834346424956498, 0.5255324099163290, 0.7966664774136267, 0.9602898564975363
        ]
        private static let gl8Weights: [Double] = [
            0.1012285362903763, 0.2223810344533745, 0.3137066458778873, 0.3626837833783620,
            0.3626837833783620, 0.3137066458778873, 0.2223810344533745, 0.1012285362903763
        ]
    }

    public struct Circle: Sendable, Hashable {
        public let center: SVGVec2
        public let radius: Double
    }

    public static func firstNonZero(_ candidates: [SVGVec2]) -> SVGVec2? {
        for v in candidates where abs(v.x) + abs(v.y) > 1e-12 {
            return v
        }
        return nil
    }

    public static func sameDirection(_ a: SVGVec2?, _ b: SVGVec2?, limit: Double = maxTangentTurn) -> Bool {
        guard let a, let b else { return true }
        return abs(atan2(a.cross(b), a.dot(b))) <= limit
    }

    public static func segmentTangents(_ seg: SVGCanonSegment, start: SVGVec2) -> (start: SVGVec2?, end: SVGVec2?) {
        switch seg {
            case .cubicTo(let c):
                let cs = CubicSeg(p0: start, p1: c.c1, p2: c.c2, p3: c.end)
                return (cs.startTangent(), cs.endTangent())
            case .quadTo(let q):
                return (
                    firstNonZero([q.c1 - start, q.end - start]),
                    firstNonZero([q.end - q.c1, q.end - start])
                )
            case .arcTo(let a):
                guard let cp = SVGArcMath.centerParameters(start: start, arc: a) else {
                    let v = firstNonZero([a.end - start])
                    return (v, v)
                }
                return (
                    firstNonZero([SVGArcMath.tangent(on: cp, t: 0)]),
                    firstNonZero([SVGArcMath.tangent(on: cp, t: 1)])
                )
            case .lineTo(let end), .moveTo(let end):
                let v = firstNonZero([end - start])
                return (v, v)
            case .closePath:
                return (nil, nil)
        }
    }

    public static func keepsTangents(
        original: SVGCanonSegment,
        replacement: SVGCanonSegment,
        start: SVGVec2,
        limit: Double = maxTangentTurn
    ) -> Bool {
        let a = segmentTangents(original, start: start)
        let b = segmentTangents(replacement, start: start)
        return sameDirection(a.start, b.start, limit: limit) && sameDirection(a.end, b.end, limit: limit)
    }

    /// Projection parameter `t ∈ [0, 1]` of `point` on finite chord `a -> b` if within `tolerance`.
    public static func onChord(
        point: SVGVec2,
        start a: SVGVec2,
        end b: SVGVec2,
        tolerance: Double
    ) -> Double? {
        let len = a.distance(to: b)
        guard len > 0 else { return nil }
        let ux = (b.x - a.x) / len
        let uy = (b.y - a.y) / len
        let perp = abs((point.x - a.x) * uy - (point.y - a.y) * ux)
        guard perp <= tolerance else { return nil }
        let t = ((point.x - a.x) * ux + (point.y - a.y) * uy) / len
        return (t >= -1e-9 && t <= 1.0 + 1e-9) ? t : nil
    }

    public static func circumcircle(_ a: SVGVec2, _ b: SVGVec2, _ c: SVGVec2) -> Circle? {
        let det = 2.0 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y))
        guard abs(det) > 1e-9 else { return nil }
        let aa = a.x * a.x + a.y * a.y
        let bb = b.x * b.x + b.y * b.y
        let cc = c.x * c.x + c.y * c.y
        let cx = (aa * (b.y - c.y) + bb * (c.y - a.y) + cc * (a.y - b.y)) / det
        let cy = (aa * (c.x - b.x) + bb * (a.x - c.x) + cc * (b.x - a.x)) / det
        let center = SVGVec2(x: cx, y: cy)
        let r = center.distance(to: a)
        guard r.isFinite, r > 1e-9 else { return nil }
        return Circle(center: center, radius: r)
    }

    /// Exact analytic bounding box of a canonical path (solving quadratic/cubic/arc extrema).
    public static func exactBounds(of segments: [SVGCanonSegment]) -> SVGBounds {
        var bounds = SVGBounds.empty
        var cur = SVGVec2.zero
        var start = SVGVec2.zero
        for seg in segments {
            switch seg {
                case .moveTo(let p):
                    cur = p
                    start = p
                    bounds.include(p)
                case .lineTo(let p):
                    bounds.include(cur)
                    bounds.include(p)
                    cur = p
                case .quadTo(let q):
                    includeQuadBounds(p0: cur, p1: q.c1, p2: q.end, into: &bounds)
                    cur = q.end
                case .cubicTo(let c):
                    includeCubicBounds(CubicSeg(p0: cur, p1: c.c1, p2: c.c2, p3: c.end), into: &bounds)
                    cur = c.end
                case .arcTo(let a):
                    SVGArcMath.includeBounds(start: cur, arc: a, into: &bounds)
                    cur = a.end
                case .closePath:
                    cur = start
            }
        }
        return bounds
    }

    public static func autoPrecision(forMaxDimension size: Double) -> Int {
        guard size > 0, size.isFinite else { return 3 }
        return max(0, min(6, 3 + Int(round(log10(24.0 / size)))))
    }

    public static func resolvePrecision(_ mode: SVGPrecision, maxDimension: Double) -> Int {
        switch mode {
            case .auto: return autoPrecision(forMaxDimension: maxDimension)
            case .fixed(let digits): return max(0, min(10, digits))
        }
    }

    /// Rounds `value` to `digits` decimals with halves rounded away from zero (mirror-symmetric).
    public static func roundSymmetric(_ value: Double, digits: Int) -> Double {
        guard value.isFinite else { return 0 }
        let factor = pow(10.0, Double(digits))
        let scaled = value * factor
        let rounded = scaled >= 0 ? floor(scaled + 0.5) : ceil(scaled - 0.5)
        let result = rounded / factor
        return result == 0 ? 0 : result
    }

    private static func includeQuadBounds(
        p0: SVGVec2,
        p1: SVGVec2,
        p2: SVGVec2,
        into bounds: inout SVGBounds
    ) {
        bounds.include(p0)
        bounds.include(p2)
        for (a0, a1, a2) in [(p0.x, p1.x, p2.x), (p0.y, p1.y, p2.y)] {
            let denom = a0 - 2 * a1 + a2
            guard abs(denom) > 1e-12 else { continue }
            let t = (a0 - a1) / denom
            if t > 0 && t < 1 {
                let u = 1 - t
                bounds.include(
                    SVGVec2(
                        x: u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x,
                        y: u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y
                    )
                )
            }
        }
    }

    private struct AxisCubic {
        let a0: Double
        let a1: Double
        let a2: Double
        let a3: Double
    }

    private static func includeCubicBounds(_ c: CubicSeg, into bounds: inout SVGBounds) {
        bounds.include(c.p0)
        bounds.include(c.p3)
        let axes = [
            AxisCubic(a0: c.p0.x, a1: c.p1.x, a2: c.p2.x, a3: c.p3.x),
            AxisCubic(a0: c.p0.y, a1: c.p1.y, a2: c.p2.y, a3: c.p3.y)
        ]
        for ax in axes {
            let qa = -ax.a0 + 3 * ax.a1 - 3 * ax.a2 + ax.a3
            let qb = 2 * (ax.a0 - 2 * ax.a1 + ax.a2)
            let qc = ax.a1 - ax.a0
            for t in SVGPolySolver.solveQuadratic(c0: qc, c1: qb, c2: qa) where t > 0 && t < 1 {
                bounds.include(c.eval(t))
            }
        }
    }
}
