internal import Foundation

extension SVGPathRewriter {
    private static let circleSampleTs: [Double] = [0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0]

    struct ArcFit {
        let arc: SVGCanonSegment.Arc
        let circle: SVGGeometry.Circle
        let deltaAngle: Double
    }

    struct ArcRun {
        let arc: SVGCanonSegment.Arc
        let nextIndex: Int
    }

    // swiftlint:disable:next function_parameter_count
    static func chooseBestCubicRewrite(
        _ c: SVGCanonSegment.Cubic,
        start: SVGVec2,
        next: SVGCanonSegment?,
        tolerance: Double,
        precision: Int,
        options: SVGOptimizeOptions
    ) -> SVGCanonSegment {
        let orig = SVGCanonSegment.cubicTo(c)
        let halfStep = 0.5 * pow(10.0, Double(-precision))
        let preservesNextS: Bool =
            if case .cubicTo(let n) = next {
                abs(n.c1.x - (2.0 * c.end.x - c.c2.x)) <= halfStep
                    && abs(n.c1.y - (2.0 * c.end.y - c.c2.y)) <= halfStep
            } else {
                false
            }
        var best = orig
        var bestCost = roughCost(orig, start: start, precision: precision) - (preservesNextS ? 6 : 0)

        if options.convertToQuadratic, let q = cubicToQuadExact(c, start: start, tolerance: tolerance) {
            let cost = roughCost(.quadTo(q), start: start, precision: precision)
            if cost < bestCost {
                best = .quadTo(q)
                bestCost = cost
            }
        }
        if options.makeArcs, let fit = fitSingleArc(c, start: start, tolerance: tolerance, options: options) {
            if roughCost(.arcTo(fit.arc), start: start, precision: precision) < bestCost {
                best = .arcTo(fit.arc)
            }
        }
        return best
    }

    static func fitSingleArc(
        _ c: SVGCanonSegment.Cubic,
        start: SVGVec2,
        tolerance: Double,
        options: SVGOptimizeOptions
    ) -> ArcFit? {
        let seg = SVGGeometry.CubicSeg(p0: start, p1: c.c1, p2: c.c2, p3: c.end)
        guard let circle = SVGGeometry.circumcircle(start, seg.eval(0.5), c.end) else { return nil }
        let arcTol = min(options.arcThreshold * tolerance, options.arcTolerancePercent * circle.radius / 100.0)
        guard let delta = cubicFitsCircle(seg, circle: circle, tolerance: arcTol, backend: options.backend) else {
            return nil
        }
        let arc = SVGCanonSegment.Arc(
            rx: circle.radius,
            ry: circle.radius,
            rotation: 0,
            largeArc: abs(delta) > .pi,
            sweep: delta > 0,
            end: c.end
        )
        guard centerMatches(arc: arc, start: start, expected: circle, tolerance: arcTol),
            SVGGeometry.keepsTangents(original: .cubicTo(c), replacement: .arcTo(arc), start: start)
        else { return nil }
        return ArcFit(arc: arc, circle: circle, deltaAngle: delta)
    }

    static func fitCubicArcRun(
        input: [SVGCanonSegment],
        startIndex: Int,
        startPoint: SVGVec2,
        tolerance: Double,
        options: SVGOptimizeOptions
    ) -> ArcRun? {
        guard case .cubicTo(let firstCubic) = input[startIndex],
            let first = fitSingleArc(firstCubic, start: startPoint, tolerance: tolerance, options: options)
        else { return nil }

        let circle = first.circle
        let arcTol = min(options.arcThreshold * tolerance, options.arcTolerancePercent * circle.radius / 100.0)
        var totalDelta = first.deltaAngle
        var cur = firstCubic.end
        var endIndex = startIndex

        while endIndex + 1 < input.count, case .cubicTo(let nextCubic) = input[endIndex + 1] {
            let seg = SVGGeometry.CubicSeg(p0: cur, p1: nextCubic.c1, p2: nextCubic.c2, p3: nextCubic.end)
            guard let d = cubicFitsCircle(seg, circle: circle, tolerance: arcTol, backend: options.backend),
                (d > 0) == (totalDelta > 0),
                abs(totalDelta + d) <= 1.5 * .pi + 1e-9,
                nextCubic.end.distance(to: startPoint) > arcTol
            else { break }
            totalDelta += d
            cur = nextCubic.end
            endIndex += 1
        }
        guard endIndex > startIndex else { return nil }

        let merged = SVGCanonSegment.Arc(
            rx: circle.radius,
            ry: circle.radius,
            rotation: 0,
            largeArc: abs(totalDelta) > .pi,
            sweep: totalDelta > 0,
            end: cur
        )
        guard centerMatches(arc: merged, start: startPoint, expected: circle, tolerance: arcTol) else { return nil }
        return ArcRun(arc: merged, nextIndex: endIndex + 1)
    }

    // swiftlint:disable:next function_parameter_count
    static func mergeConsecutiveArcs(
        first: SVGCanonSegment.Arc,
        firstStart: SVGVec2,
        second: SVGCanonSegment.Arc,
        secondStart: SVGVec2,
        tolerance: Double,
        options: SVGOptimizeOptions
    ) -> SVGCanonSegment.Arc? {
        guard first.sweep == second.sweep,
            abs(first.rx - first.ry) <= 1e-6 * max(1.0, first.rx),
            abs(second.rx - second.ry) <= 1e-6 * max(1.0, second.rx),
            let c1 = SVGArcMath.centerParameters(start: firstStart, arc: first),
            let c2 = SVGArcMath.centerParameters(start: secondStart, arc: second)
        else { return nil }
        let arcTol = min(options.arcThreshold * tolerance, options.arcTolerancePercent * c1.rx / 100.0)
        let total = abs(c1.deltaAngle) + abs(c2.deltaAngle)
        guard c1.center.distance(to: c2.center) <= arcTol,
            abs(c1.rx - c2.rx) <= arcTol,
            total <= 1.5 * .pi + 1e-9,
            second.end.distance(to: firstStart) > arcTol
        else { return nil }
        let merged = SVGCanonSegment.Arc(
            rx: c1.rx,
            ry: c1.rx,
            rotation: 0,
            largeArc: total > .pi,
            sweep: first.sweep,
            end: second.end
        )
        let circle = SVGGeometry.Circle(center: c1.center, radius: c1.rx)
        return centerMatches(arc: merged, start: firstStart, expected: circle, tolerance: arcTol) ? merged : nil
    }

    private static func cubicFitsCircle(
        _ seg: SVGGeometry.CubicSeg,
        circle: SVGGeometry.Circle,
        tolerance: Double,
        backend: SVGKernelBackend
    ) -> Double? {
        let pts = SVGKernelDispatch.evalCubicBatch(
            p0: seg.p0,
            p1: seg.p1,
            p2: seg.p2,
            p3: seg.p3,
            ts: circleSampleTs,
            backend: backend
        )
        let maxErr = SVGKernelDispatch.circleMaxError(
            xs: pts.xs,
            ys: pts.ys,
            center: circle.center,
            radius: circle.radius,
            backend: backend
        )
        guard maxErr <= tolerance else { return nil }

        let a0 = atan2(seg.p0.y - circle.center.y, seg.p0.x - circle.center.x)
        let ccw =
            (seg.p0.x - circle.center.x) * (seg.p1.y - seg.p0.y) - (seg.p0.y - circle.center.y) * (seg.p1.x - seg.p0.x)
            >= 0
        var delta = atan2(seg.p3.y - circle.center.y, seg.p3.x - circle.center.x) - a0
        if ccw && delta < 0 { delta += 2.0 * .pi }
        if !ccw && delta > 0 { delta -= 2.0 * .pi }

        let mid = seg.eval(0.5)
        let m = atan2(mid.y - circle.center.y, mid.x - circle.center.x) - a0 - delta * 0.5
        return abs(atan2(sin(m), cos(m))) <= 0.1 ? delta : nil
    }

    private static func centerMatches(
        arc: SVGCanonSegment.Arc,
        start: SVGVec2,
        expected: SVGGeometry.Circle,
        tolerance: Double
    ) -> Bool {
        guard let cp = SVGArcMath.centerParameters(start: start, arc: arc) else { return false }
        return cp.center.distance(to: expected.center) <= tolerance && abs(cp.rx - arc.rx) <= tolerance
    }

    private static func roughCost(_ seg: SVGCanonSegment, start: SVGVec2, precision: Int) -> Int {
        func deltaCost(_ points: [SVGVec2]) -> Int {
            points.reduce(0) { sum, pt in
                sum + SVGPathEncoder.minifyNumber(pt.x - start.x, digits: precision).utf8.count
                    + SVGPathEncoder.minifyNumber(pt.y - start.y, digits: precision).utf8.count + 2
            }
        }
        switch seg {
            case .cubicTo(let c): return 1 + deltaCost([c.c1, c.c2, c.end])
            case .quadTo(let q): return 1 + deltaCost([q.c1, q.end])
            case .arcTo(let a):
                let rCost =
                    SVGPathEncoder.minifyNumber(a.rx, digits: precision).utf8.count
                    + SVGPathEncoder.minifyNumber(a.ry, digits: precision).utf8.count + 2
                return 5 + rCost + deltaCost([a.end])
            default: return 12
        }
    }
}
