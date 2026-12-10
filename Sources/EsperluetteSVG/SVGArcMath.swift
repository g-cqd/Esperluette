internal import Foundation

/// Exact SVG F.6.5 / F.6.6 elliptical arc center parameterization, evaluation, bounds, and cubic conversion.
public enum SVGArcMath {
    public struct CenterParams: Sendable, Hashable {
        public let center: SVGVec2
        public let rx: Double
        public let ry: Double
        public let phi: Double
        public let startAngle: Double
        public let deltaAngle: Double
    }

    public static func centerParameters(
        start: SVGVec2,
        arc: SVGCanonSegment.Arc
    ) -> CenterParams? {
        var rx = abs(arc.rx)
        var ry = abs(arc.ry)
        guard rx > 1e-12, ry > 1e-12 else { return nil }
        let dx2 = (start.x - arc.end.x) * 0.5
        let dy2 = (start.y - arc.end.y) * 0.5
        if abs(dx2) <= 1e-12 && abs(dy2) <= 1e-12 { return nil }

        let phi = arc.rotation * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        let x1p2 = x1p * x1p
        let y1p2 = y1p * y1p
        let lambda = x1p2 / (rx * rx) + y1p2 / (ry * ry)
        if lambda > 1.0 {
            let s = sqrt(lambda)
            rx *= s
            ry *= s
        }

        let rx2 = rx * rx
        let ry2 = ry * ry
        let num = max(0.0, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2)
        let den = rx2 * y1p2 + ry2 * x1p2
        let factor = den > 0 ? sqrt(num / den) * (arc.largeArc == arc.sweep ? -1.0 : 1.0) : 0.0
        let cxp = factor * (rx * y1p / ry)
        let cyp = factor * (-ry * x1p / rx)

        let mx = (start.x + arc.end.x) * 0.5
        let my = (start.y + arc.end.y) * 0.5
        let cx = cosPhi * cxp - sinPhi * cyp + mx
        let cy = sinPhi * cxp + cosPhi * cyp + my

        let ux = (x1p - cxp) / rx
        let uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx
        let vy = (-y1p - cyp) / ry
        let theta1 = angleBetween(ux: 1, uy: 0, vx: ux, vy: uy)
        var dTheta = angleBetween(ux: ux, uy: uy, vx: vx, vy: vy)
        if !arc.sweep && dTheta > 0 { dTheta -= 2 * .pi }
        if arc.sweep && dTheta < 0 { dTheta += 2 * .pi }

        return CenterParams(
            center: SVGVec2(x: cx, y: cy),
            rx: rx,
            ry: ry,
            phi: phi,
            startAngle: theta1,
            deltaAngle: dTheta
        )
    }

    public static func point(on params: CenterParams, t: Double) -> SVGVec2 {
        evaluate(on: params, t: t, derivative: false)
    }

    public static func tangent(on params: CenterParams, t: Double) -> SVGVec2 {
        evaluate(on: params, t: t, derivative: true)
    }

    private static func evaluate(on params: CenterParams, t: Double, derivative: Bool) -> SVGVec2 {
        let angle = params.startAngle + params.deltaAngle * t
        let cosP = cos(params.phi)
        let sinP = sin(params.phi)
        let ca = cos(angle)
        let sa = sin(angle)
        if derivative {
            let sign = params.deltaAngle >= 0 ? 1.0 : -1.0
            return SVGVec2(
                x: sign * (-params.rx * sa * cosP - params.ry * ca * sinP),
                y: sign * (-params.rx * sa * sinP + params.ry * ca * cosP)
            )
        }
        return SVGVec2(
            x: params.center.x + params.rx * ca * cosP - params.ry * sa * sinP,
            y: params.center.y + params.rx * ca * sinP + params.ry * sa * cosP
        )
    }

    public static func includeBounds(start: SVGVec2, arc: SVGCanonSegment.Arc, into bounds: inout SVGBounds) {
        bounds.include(start)
        bounds.include(arc.end)
        guard let p = centerParameters(start: start, arc: arc) else { return }
        let cosP = cos(p.phi)
        let sinP = sin(p.phi)
        let tx = atan2(-p.ry * sinP, p.rx * cosP)
        let ty = atan2(p.ry * cosP, p.rx * sinP)
        for base in [tx, tx + .pi, ty, ty + .pi] {
            if let t = normalizedParam(angle: base, start: p.startAngle, delta: p.deltaAngle) {
                bounds.include(point(on: p, t: t))
            }
        }
    }

    public static func toCubics(
        start: SVGVec2,
        arc: SVGCanonSegment.Arc,
        maxSegmentAngle: Double = .pi / 2.0
    ) -> [SVGCanonSegment.Cubic] {
        guard let p = centerParameters(start: start, arc: arc) else { return [] }
        let segs = max(1, Int(ceil(abs(p.deltaAngle) / max(1e-3, maxSegmentAngle))))
        let step = p.deltaAngle / Double(segs)
        let alpha = (4.0 / 3.0) * tan(step * 0.25)
        let cosP = cos(p.phi)
        let sinP = sin(p.phi)

        var out: [SVGCanonSegment.Cubic] = []
        out.reserveCapacity(segs)
        for i in 0 ..< segs {
            let a0 = p.startAngle + Double(i) * step
            let a1 = a0 + step
            let c0 = cos(a0)
            let s0 = sin(a0)
            let c1 = cos(a1)
            let s1 = sin(a1)
            let q0 = SVGVec2(x: c0 - alpha * s0, y: s0 + alpha * c0)
            let q1 = SVGVec2(x: c1 + alpha * s1, y: s1 - alpha * c1)
            let endPt =
                i == segs - 1
                ? arc.end
                : transformUnit(SVGVec2(x: c1, y: s1), params: p, cosP: cosP, sinP: sinP)
            out.append(
                .init(
                    c1: transformUnit(q0, params: p, cosP: cosP, sinP: sinP),
                    c2: transformUnit(q1, params: p, cosP: cosP, sinP: sinP),
                    end: endPt
                )
            )
        }
        return out
    }

    private static func transformUnit(
        _ u: SVGVec2,
        params: CenterParams,
        cosP: Double,
        sinP: Double
    ) -> SVGVec2 {
        let sx = params.rx * u.x
        let sy = params.ry * u.y
        return SVGVec2(
            x: params.center.x + sx * cosP - sy * sinP,
            y: params.center.y + sx * sinP + sy * cosP
        )
    }

    private static func angleBetween(ux: Double, uy: Double, vx: Double, vy: Double) -> Double {
        let sign = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0
        let denom = hypot(ux, uy) * hypot(vx, vy)
        guard denom > 0 else { return 0 }
        let ratio = max(-1.0, min(1.0, (ux * vx + uy * vy) / denom))
        return sign * acos(ratio)
    }

    private static func normalizedParam(angle: Double, start: Double, delta: Double) -> Double? {
        guard abs(delta) > 1e-12 else { return nil }
        let twoPi = 2.0 * .pi
        var diff = (angle - start).truncatingRemainder(dividingBy: twoPi)
        guard delta > 0 else {
            if diff > 0 { diff -= twoPi }
            return diff > delta ? diff / delta : nil
        }
        if diff < 0 { diff += twoPi }
        return diff < delta ? diff / delta : nil
    }
}
