internal import Foundation

/// Geometric rewrites on canonical segments:
/// - Zero-length / degenerate segment pruning (preserving dot subpaths `M x y Z`)
/// - Flat cubic / quadratic / arc → line straightening (within `tolerance` & `MAX_TURN`)
/// - Exact Farin/Lachance cubic → quadratic degree reduction (`sqrt(3)/36 * ||Δ³P||`)
/// - Circular arc fitting & consecutive same-circle arc merging (`SVGPathRewriter+Arcs.swift`)
public enum SVGPathRewriter {
    public static func simplifyGeometry(
        _ input: [SVGCanonSegment],
        tolerance: Double,
        precision: Int,
        options: SVGOptimizeOptions
    ) -> [SVGCanonSegment] {
        var state = RewriteState(capacity: input.count)
        let zero = min(1e-9, 0.1 * max(1e-9, tolerance))
        var i = 0
        while i < input.count {
            i = stepSegment(
                input: input,
                index: i,
                zero: zero,
                tolerance: tolerance,
                precision: precision,
                options: options,
                state: &state
            )
        }
        state.endSubpath()
        return state.out
    }

    private struct RewriteState {
        var out: [SVGCanonSegment] = []
        var cur = SVGVec2.zero
        var subStart = SVGVec2.zero
        var prevStart = SVGVec2.zero
        var dot = false

        init(capacity: Int) {
            out.reserveCapacity(capacity)
        }

        mutating func endSubpath() {
            if dot, case .moveTo = out.last { out.append(.closePath) }
            dot = false
        }
    }

    // swiftlint:disable:next function_parameter_count
    private static func stepSegment(
        input: [SVGCanonSegment],
        index i: Int,
        zero: Double,
        tolerance: Double,
        precision: Int,
        options: SVGOptimizeOptions,
        state: inout RewriteState
    ) -> Int {
        var seg = input[i]
        if case .moveTo(let p) = seg {
            state.endSubpath()
            if case .moveTo = state.out.last { state.out.removeLast() }
            state.out.append(seg)
            state.cur = p
            state.subStart = p
            return i + 1
        }
        if case .closePath = seg {
            handleClosePath(out: &state.out, subStart: state.subStart, tolerance: tolerance, dot: &state.dot)
            state.cur = state.subStart
            return i + 1
        }
        if isZeroSegment(seg, start: state.cur, eps: zero) {
            if case .arcTo = seg { return i + 1 }
            if case .closePath = state.out.last { state.out.append(.moveTo(state.subStart)) }
            if case .moveTo = state.out.last { state.dot = true }
            return i + 1
        }
        if case .arcTo(let arc) = seg {
            seg = simplifyFlatArc(arc, start: state.cur, tolerance: tolerance)
        }
        if case .cubicTo = seg, options.makeArcs,
            let run = fitCubicArcRun(
                input: input,
                startIndex: i,
                startPoint: state.cur,
                tolerance: tolerance,
                options: options
            )
        {
            state.out.append(.arcTo(run.arc))
            state.prevStart = state.cur
            state.cur = run.arc.end
            return run.nextIndex
        }
        if options.straightCurves, isFlatCurve(seg, start: state.cur, tolerance: tolerance), let end = seg.endPoint {
            let line = SVGCanonSegment.lineTo(end)
            if SVGGeometry.keepsTangents(original: seg, replacement: line, start: state.cur) { seg = line }
        }
        if case .cubicTo(let c) = seg {
            seg = chooseBestCubicRewrite(
                c,
                start: state.cur,
                next: i + 1 < input.count ? input[i + 1] : nil,
                tolerance: tolerance,
                precision: precision,
                options: options
            )
        }
        if case .arcTo(let curArc) = seg, case .arcTo(let prevArc) = state.out.last,
            let merged = mergeConsecutiveArcs(
                first: prevArc,
                firstStart: state.prevStart,
                second: curArc,
                secondStart: state.cur,
                tolerance: tolerance,
                options: options
            )
        {
            state.out[state.out.count - 1] = .arcTo(merged)
            state.cur = curArc.end
            return i + 1
        }
        state.out.append(seg)
        state.prevStart = state.cur
        if let end = seg.endPoint { state.cur = end }
        return i + 1
    }

    private static func handleClosePath(
        out: inout [SVGCanonSegment],
        subStart: SVGVec2,
        tolerance: Double,
        dot: inout Bool
    ) {
        dot = false
        guard let last = out.last else { return }
        if case .moveTo = last {
            out.append(.closePath)
            return
        }
        if case .closePath = last { return }
        if case .arcTo = last {
            out.append(.closePath)
            return
        }
        if let end = last.endPoint, end != subStart,
            abs(end.x - subStart.x) <= tolerance,
            abs(end.y - subStart.y) <= tolerance
        {
            let delta = subStart - end
            switch last {
                case .lineTo: out[out.count - 1] = .lineTo(subStart)
                case .quadTo(var q):
                    q.end = subStart
                    out[out.count - 1] = .quadTo(q)
                case .cubicTo(var c):
                    c.c2 = c.c2 + delta
                    c.end = subStart
                    out[out.count - 1] = .cubicTo(c)
                default: break
            }
        }
        out.append(.closePath)
    }

    private static func isZeroSegment(_ seg: SVGCanonSegment, start: SVGVec2, eps: Double) -> Bool {
        guard let end = seg.endPoint,
            abs(end.x - start.x) <= eps,
            abs(end.y - start.y) <= eps
        else { return false }
        switch seg {
            case .lineTo, .arcTo: return true
            case .quadTo(let q):
                return abs(q.c1.x - start.x) <= eps && abs(q.c1.y - start.y) <= eps
            case .cubicTo(let c):
                return abs(c.c1.x - start.x) <= eps && abs(c.c1.y - start.y) <= eps
                    && abs(c.c2.x - start.x) <= eps && abs(c.c2.y - start.y) <= eps
            default: return false
        }
    }

    private static func simplifyFlatArc(
        _ arc: SVGCanonSegment.Arc,
        start: SVGVec2,
        tolerance: Double
    ) -> SVGCanonSegment {
        if arc.rx <= 1e-12 || arc.ry <= 1e-12 { return .lineTo(arc.end) }
        guard let cp = SVGArcMath.centerParameters(start: start, arc: arc) else { return .arcTo(arc) }
        let mid = SVGArcMath.point(on: cp, t: 0.5)
        let chord = start.distance(to: arc.end)
        guard chord > 0 else { return .arcTo(arc) }
        let dev = abs((mid.x - start.x) * (arc.end.y - start.y) - (mid.y - start.y) * (arc.end.x - start.x)) / chord
        return dev <= tolerance ? .lineTo(arc.end) : .arcTo(arc)
    }

    private static func isFlatCurve(_ seg: SVGCanonSegment, start: SVGVec2, tolerance: Double) -> Bool {
        switch seg {
            case .quadTo(let q):
                return SVGGeometry.onChord(point: q.c1, start: start, end: q.end, tolerance: tolerance) != nil
            case .cubicTo(let c):
                guard let t1 = SVGGeometry.onChord(point: c.c1, start: start, end: c.end, tolerance: tolerance),
                    let t2 = SVGGeometry.onChord(point: c.c2, start: start, end: c.end, tolerance: tolerance)
                else { return false }
                return t1 <= t2 + 1e-9
            default:
                return false
        }
    }

    /// Exact Farin/Lachance cubic → quadratic degree reduction:
    /// `E_inf = (sqrt(3)/36) * ||P3 - 3*P2 + 3*P1 - P0||`.
    public static func cubicToQuadExact(
        _ c: SVGCanonSegment.Cubic,
        start: SVGVec2,
        tolerance: Double
    ) -> SVGCanonSegment.Quad? {
        let dx = (c.end.x - start.x) + 3.0 * (c.c1.x - c.c2.x)
        let dy = (c.end.y - start.y) + 3.0 * (c.c1.y - c.c2.y)
        guard 0.048112522432468816 * hypot(dx, dy) <= tolerance else { return nil }
        let q1 = SVGVec2(
            x: 0.75 * (c.c1.x + c.c2.x) - 0.25 * (start.x + c.end.x),
            y: 0.75 * (c.c1.y + c.c2.y) - 0.25 * (start.y + c.end.y)
        )
        let quad = SVGCanonSegment.Quad(c1: q1, end: c.end)
        guard SVGGeometry.keepsTangents(original: .cubicTo(c), replacement: .quadTo(quad), start: start) else {
            return nil
        }
        return quad
    }
}
