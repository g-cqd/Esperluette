internal import Foundation

/// Geometry of an axis-aligned sharp or rounded SVG 2 rectangle.
public struct SVGRectSpec: Sendable, Hashable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let rx: Double
    public let ry: Double
}

/// W3C SVG 2 Section 10 native geometric primitive recovered from a `<path>` element,
/// verified against the original path geometry via `SVGErrorVerifier`.
public enum SVGRecoveredPrimitive: Sendable, Hashable {
    case line(x1: Double, y1: Double, x2: Double, y2: Double)
    case circle(cx: Double, cy: Double, r: Double)
    case ellipse(cx: Double, cy: Double, rx: Double, ry: Double)
    case rect(SVGRectSpec)
    /// Concentric opposite-winding circular ring rendered as a single stroked `<circle>`.
    case strokedCircle(cx: Double, cy: Double, r: Double, strokeWidth: Double)
    /// Concentric opposite-winding elliptical ring rendered as a single stroked `<ellipse>`.
    case strokedEllipse(cx: Double, cy: Double, rx: Double, ry: Double, strokeWidth: Double)
    /// Concentric opposite-winding rounded/sharp rectangular ring rendered as a single stroked `<rect>`.
    case strokedRect(SVGRectSpec, strokeWidth: Double)

    /// Renders the SVG 2 element markup using shortest valid numeric formatting.
    public func renderTag(attributes: String, fillValue: String?, precision: Int) -> String {
        func f(_ v: Double) -> String { SVGPathEncoder.minifyNumber(v, digits: precision) }
        func nonZeroAttrs(_ pairs: [(String, Double)]) -> String {
            pairs.reduce(into: "") { acc, item in
                if item.1 != 0 { acc += " \(item.0)=\"\(f(item.1))\"" }
            }
        }
        func strokeTail(_ sw: Double) -> String {
            " fill=\"none\" stroke=\"\(fillValue ?? "currentColor")\" stroke-width=\"\(f(sw))\"\(attributes)"
        }
        func rectAttrs(_ r: SVGRectSpec) -> String {
            var s = nonZeroAttrs([("x", r.x), ("y", r.y)]) + " width=\"\(f(r.width))\" height=\"\(f(r.height))\""
            if r.rx > 0 {
                let rxS = f(r.rx)
                let ryS = f(r.ry)
                s += " rx=\"\(rxS)\""
                if ryS != rxS { s += " ry=\"\(ryS)\"" }
            }
            return s
        }

        func circleTag(cx: Double, cy: Double, r: Double, tail: String) -> String {
            "<circle\(nonZeroAttrs([("cx", cx), ("cy", cy)])) r=\"\(f(r))\"\(tail)/>"
        }

        func ellipseTag(cx: Double, cy: Double, rx: Double, ry: Double, tail: String) -> String {
            let center = nonZeroAttrs([("cx", cx), ("cy", cy)])
            return "<ellipse\(center) rx=\"\(f(rx))\" ry=\"\(f(ry))\"\(tail)/>"
        }

        switch self {
            case .line(let x1, let y1, let x2, let y2):
                let body = nonZeroAttrs([("x1", x1), ("y1", y1), ("x2", x2), ("y2", y2)])
                return "<line\(body)\(attributes)/>"
            case .circle(let cx, let cy, let r):
                return circleTag(cx: cx, cy: cy, r: r, tail: attributes)
            case .ellipse(let cx, let cy, let rx, let ry):
                return ellipseTag(cx: cx, cy: cy, rx: rx, ry: ry, tail: attributes)
            case .rect(let spec):
                return "<rect\(rectAttrs(spec))\(attributes)/>"
            case .strokedCircle(let cx, let cy, let r, let sw):
                return circleTag(cx: cx, cy: cy, r: r, tail: strokeTail(sw))
            case .strokedEllipse(let cx, let cy, let rx, let ry, let sw):
                return ellipseTag(cx: cx, cy: cy, rx: rx, ry: ry, tail: strokeTail(sw))
            case .strokedRect(let spec, let sw):
                return "<rect\(rectAttrs(spec))\(strokeTail(sw))/>"
        }
    }
}

/// Reverse geometric shape detector: recovers exact SVG 2 `<circle>`, `<ellipse>`, `<rect>` (sharp,
/// rounded, pill/stadium), `<line>`, and concentric stroked rings directly from `<path>` segments,
/// strictly gated by two-sided symmetric Hausdorff verification (`SVGErrorVerifier`).
public enum SVGPrimitiveDetector {
    /// Detects a native SVG 2 primitive for a parsed path (`allowStrokeRing` is only true when the
    /// `<path>` has a solid `fill`, no existing `stroke`, and no `fill-opacity`/`transform` caveats).
    public static func detect(
        in segments: [SVGCanonSegment],
        tolerance: Double,
        precision: Int,
        allowStrokeRing: Bool = false,
        backend: SVGKernelBackend = .simd
    ) -> SVGRecoveredPrimitive? {
        let subpaths = SVGErrorVerifier.splitSubpaths(segments)
        if subpaths.count == 1 {
            return detectSingleSubpath(subpaths[0], tolerance: tolerance, precision: precision, backend: backend)
        }
        if allowStrokeRing && subpaths.count == 2 {
            return detectConcentricRing(
                first: subpaths[0],
                second: subpaths[1],
                tolerance: tolerance,
                precision: precision,
                backend: backend
            )
        }
        return nil
    }

    private static func detectSingleSubpath(
        _ sub: [SVGCanonSegment],
        tolerance: Double,
        precision: Int,
        backend: SVGKernelBackend
    ) -> SVGRecoveredPrimitive? {
        if sub.count == 2, case .moveTo(let a) = sub[0], case .lineTo(let b) = sub[1], a != b {
            return .line(
                x1: SVGGeometry.roundSymmetric(a.x, digits: precision),
                y1: SVGGeometry.roundSymmetric(a.y, digits: precision),
                x2: SVGGeometry.roundSymmetric(b.x, digits: precision),
                y2: SVGGeometry.roundSymmetric(b.y, digits: precision)
            )
        }
        let subMaxDim = SVGGeometry.exactBounds(of: sub).maxDimension
        let ellTol = max(tolerance, min(2.5 * tolerance, 0.0005 * max(1.0, subMaxDim)))
        if let ell = SVGPathRewriter.detectAxisAlignedEllipse(in: sub, tolerance: ellTol, backend: backend) {
            let cx = SVGGeometry.roundSymmetric(ell.center.x, digits: precision)
            let cy = SVGGeometry.roundSymmetric(ell.center.y, digits: precision)
            let rx = SVGGeometry.roundSymmetric(ell.rx, digits: precision)
            let ry = SVGGeometry.roundSymmetric(ell.ry, digits: precision)
            let rounded = SVGPathRewriter.AxisEllipse(center: SVGVec2(x: cx, y: cy), rx: rx, ry: ry, sweep: ell.sweep)
            if SVGErrorVerifier.symmetricHausdorff(
                original: sub,
                candidate: rounded.twoArcSegments(),
                discretizationEps: max(1e-4, ellTol * 0.15),
                backend: backend
            ) <= ellTol {
                return rx == ry ? .circle(cx: cx, cy: cy, r: rx) : .ellipse(cx: cx, cy: cy, rx: rx, ry: ry)
            }
        }
        return detectRoundedRect(in: sub, tolerance: tolerance, precision: precision, backend: backend)
            .map { .rect($0) }
    }

    private static func detectConcentricRing(
        first: [SVGCanonSegment],
        second: [SVGCanonSegment],
        tolerance: Double,
        precision: Int,
        backend: SVGKernelBackend
    ) -> SVGRecoveredPrimitive? {
        let a1 = SVGErrorVerifier.signedArea(of: first, backend: backend)
        let a2 = SVGErrorVerifier.signedArea(of: second, backend: backend)
        guard a1 * a2 < 0 else { return nil }
        let (outer, inner) = abs(a1) >= abs(a2) ? (first, second) : (second, first)

        if let cOut = SVGPathRewriter.detectAxisAlignedEllipse(in: outer, tolerance: tolerance, backend: backend),
            let cIn = SVGPathRewriter.detectAxisAlignedEllipse(in: inner, tolerance: tolerance, backend: backend),
            cOut.center.distance(to: cIn.center) <= tolerance * 0.5
        {
            let swX = cOut.rx - cIn.rx
            let swY = cOut.ry - cIn.ry
            if swX > tolerance, swY > tolerance, abs(swX - swY) <= tolerance * 0.4 {
                let cx = SVGGeometry.roundSymmetric(0.5 * (cOut.center.x + cIn.center.x), digits: precision)
                let cy = SVGGeometry.roundSymmetric(0.5 * (cOut.center.y + cIn.center.y), digits: precision)
                let sw = SVGGeometry.roundSymmetric(0.5 * (swX + swY), digits: precision)
                let midRx = SVGGeometry.roundSymmetric(0.5 * (cOut.rx + cIn.rx), digits: precision)
                let midRy = SVGGeometry.roundSymmetric(0.5 * (cOut.ry + cIn.ry), digits: precision)
                let half = 0.5 * sw
                let center = SVGVec2(x: cx, y: cy)
                // Strictly verify BOTH outer and inner rendered boundaries directly against original subpaths
                // (tight 0.45 * tol budget per wall prevents hairline ring drift on ultralight icons!).
                let wallCap = max(0.5 * pow(10.0, Double(-precision)), tolerance * 0.45)
                let disc = max(1e-4, wallCap * 0.15)
                let candRx =
                    abs(midRx - midRy) <= wallCap * 0.5
                    ? SVGGeometry.roundSymmetric(0.5 * (midRx + midRy), digits: precision) : midRx
                let candRy = abs(midRx - midRy) <= wallCap * 0.5 ? candRx : midRy
                let checkOut = SVGPathRewriter.AxisEllipse(
                    center: center,
                    rx: candRx + half,
                    ry: candRy + half,
                    sweep: cOut.sweep
                )
                let checkIn = SVGPathRewriter.AxisEllipse(
                    center: center,
                    rx: candRx - half,
                    ry: candRy - half,
                    sweep: cIn.sweep
                )
                let outErr = SVGErrorVerifier.symmetricHausdorff(
                    original: outer,
                    candidate: checkOut.twoArcSegments(),
                    discretizationEps: disc,
                    backend: backend
                )
                let inErr = SVGErrorVerifier.symmetricHausdorff(
                    original: inner,
                    candidate: checkIn.twoArcSegments(),
                    discretizationEps: disc,
                    backend: backend
                )
                if outErr <= wallCap && inErr <= wallCap {
                    return candRx == candRy
                        ? .strokedCircle(cx: cx, cy: cy, r: candRx, strokeWidth: sw)
                        : .strokedEllipse(cx: cx, cy: cy, rx: candRx, ry: candRy, strokeWidth: sw)
                }
            }
        }

        if let o = detectRoundedRect(in: outer, tolerance: tolerance, precision: precision, backend: backend),
            let i = detectRoundedRect(in: inner, tolerance: tolerance, precision: precision, backend: backend)
        {
            let walls = [i.x - o.x, (o.x + o.width) - (i.x + i.width), i.y - o.y, (o.y + o.height) - (i.y + i.height)]
            let avgW = walls.reduce(0, +) * 0.25
            if avgW > tolerance, walls.allSatisfy({ abs($0 - avgW) <= tolerance * 0.5 }),
                abs(i.rx - max(0.0, o.rx - avgW)) <= tolerance,
                abs(i.ry - max(0.0, o.ry - avgW)) <= tolerance
            {
                let half = 0.5 * avgW
                let spec = SVGRectSpec(
                    x: SVGGeometry.roundSymmetric(o.x + half, digits: precision),
                    y: SVGGeometry.roundSymmetric(o.y + half, digits: precision),
                    width: SVGGeometry.roundSymmetric(o.width - avgW, digits: precision),
                    height: SVGGeometry.roundSymmetric(o.height - avgW, digits: precision),
                    rx: SVGGeometry.roundSymmetric(max(0.0, o.rx - half), digits: precision),
                    ry: SVGGeometry.roundSymmetric(max(0.0, o.ry - half), digits: precision)
                )
                return .strokedRect(spec, strokeWidth: SVGGeometry.roundSymmetric(avgW, digits: precision))
            }
        }
        return nil
    }

    private static func detectRoundedRect(
        in sub: [SVGCanonSegment],
        tolerance: Double,
        precision: Int,
        backend: SVGKernelBackend
    ) -> SVGRectSpec? {
        guard sub.count >= 4, case .moveTo(let start) = sub[0],
            SVGErrorVerifier.isClosedSubpath(sub, tolerance: tolerance)
        else { return nil }

        let bounds = SVGGeometry.exactBounds(of: sub)
        let w = bounds.width
        let h = bounds.height
        guard w > tolerance * 2, h > tolerance * 2 else { return nil }

        var rxSamples: [Double] = []
        var rySamples: [Double] = []
        let eps = max(tolerance, 1e-4)
        var cur = start
        for idx in 1 ..< sub.count {
            let seg = sub[idx]
            let end: SVGVec2? = if case .closePath = seg { start } else { seg.endPoint }
            guard let next = end else { continue }
            if case .lineTo = seg {
                recordAxisEdge(from: cur, to: next, bounds: bounds, eps: eps, rx: &rxSamples, ry: &rySamples)
            } else if case .closePath = seg, cur.distance(to: start) > eps {
                recordAxisEdge(from: cur, to: start, bounds: bounds, eps: eps, rx: &rxSamples, ry: &rySamples)
            }
            cur = next
        }

        let rxEst = rxSamples.isEmpty ? 0.5 * w : rxSamples.reduce(0, +) / Double(rxSamples.count)
        let ryEst = rySamples.isEmpty ? 0.5 * h : rySamples.reduce(0, +) / Double(rySamples.count)
        let rxRaw = max(0.0, min(0.5 * w, rxEst < eps ? 0.0 : rxEst))
        let ryRaw = max(0.0, min(0.5 * h, ryEst < eps ? 0.0 : ryEst))
        let (rxSnap, rySnap): (Double, Double) =
            abs(rxRaw - ryRaw) <= tolerance * 0.5 ? (0.5 * (rxRaw + ryRaw), 0.5 * (rxRaw + ryRaw)) : (rxRaw, ryRaw)

        let spec = SVGRectSpec(
            x: SVGGeometry.roundSymmetric(bounds.minX, digits: precision),
            y: SVGGeometry.roundSymmetric(bounds.minY, digits: precision),
            width: SVGGeometry.roundSymmetric(w, digits: precision),
            height: SVGGeometry.roundSymmetric(h, digits: precision),
            rx: SVGGeometry.roundSymmetric(rxSnap, digits: precision),
            ry: SVGGeometry.roundSymmetric(rySnap, digits: precision)
        )
        let rectTol = max(tolerance, min(2.5 * tolerance, 0.0005 * max(w, h)))
        let err = SVGErrorVerifier.symmetricHausdorff(
            original: sub,
            candidate: equivalentRectPath(spec),
            discretizationEps: max(1e-4, rectTol * 0.15),
            backend: backend
        )
        return err <= rectTol ? spec : nil
    }

    private static func recordAxisEdge(
        from a: SVGVec2,
        to b: SVGVec2,
        bounds: SVGBounds,
        eps: Double,
        rx: inout [Double],
        ry: inout [Double]
    ) {
        let onHoriz = abs(a.y - b.y) <= eps && (abs(a.y - bounds.minY) <= eps || abs(a.y - bounds.maxY) <= eps)
        let onVert = abs(a.x - b.x) <= eps && (abs(a.x - bounds.minX) <= eps || abs(a.x - bounds.maxX) <= eps)
        if onHoriz {
            rx += [min(a.x, b.x) - bounds.minX, bounds.maxX - max(a.x, b.x)]
        } else if onVert {
            ry += [min(a.y, b.y) - bounds.minY, bounds.maxY - max(a.y, b.y)]
        }
    }

    /// W3C SVG 2 Section 10.2 exact equivalent path of `<rect x y width height rx ry>`.
    public static func equivalentRectPath(_ r: SVGRectSpec) -> [SVGCanonSegment] {
        let crx = min(0.5 * r.width, max(0.0, r.rx))
        let cry = min(0.5 * r.height, max(0.0, r.ry))
        if crx <= 1e-12 || cry <= 1e-12 {
            return [
                .moveTo(SVGVec2(x: r.x, y: r.y)),
                .lineTo(SVGVec2(x: r.x + r.width, y: r.y)),
                .lineTo(SVGVec2(x: r.x + r.width, y: r.y + r.height)),
                .lineTo(SVGVec2(x: r.x, y: r.y + r.height)),
                .closePath
            ]
        }
        let x1 = r.x + r.width
        let y1 = r.y + r.height
        let corners: [(SVGVec2, SVGVec2)] = [
            (SVGVec2(x: x1 - crx, y: r.y), SVGVec2(x: x1, y: r.y + cry)),
            (SVGVec2(x: x1, y: y1 - cry), SVGVec2(x: x1 - crx, y: y1)),
            (SVGVec2(x: r.x + crx, y: y1), SVGVec2(x: r.x, y: y1 - cry)),
            (SVGVec2(x: r.x, y: r.y + cry), SVGVec2(x: r.x + crx, y: r.y))
        ]
        var segs: [SVGCanonSegment] = [.moveTo(SVGVec2(x: r.x + crx, y: r.y))]
        for (lineEnd, arcEnd) in corners {
            if let cur = segs.last?.endPoint, cur.distanceSquared(to: lineEnd) > 1e-12 {
                segs.append(.lineTo(lineEnd))
            }
            segs.append(.arcTo(.init(rx: crx, ry: cry, rotation: 0, largeArc: false, sweep: true, end: arcEnd)))
        }
        segs.append(.closePath)
        return segs
    }
}
