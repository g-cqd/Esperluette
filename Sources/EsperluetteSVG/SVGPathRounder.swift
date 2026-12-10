internal import Foundation

/// Compensated absolute-first coordinate rounding (`SVGD.js` semantics):
/// - Rounds absolute coordinates first so relative commands derived later accumulate zero drift.
/// - Protects short cubic/quadratic handles with extra digits (`controlDigits`) so smooth joins
///   never turn by more than `MAX_TURN` (0.5°).
/// - Smart arc radius rounding & splitting (`SVGPathRounder+Arcs.swift`).
/// - Post-rounding cleanup: drops zero-length segments (preserving dots `M x y Z`), collapses
///   closing lines to `Z`, and elides redundant movetos.
public enum SVGPathRounder {
    public static func round(
        _ input: [SVGCanonSegment],
        precision: Int,
        allowedError: Double
    ) -> [SVGCanonSegment] {
        var out: [SVGCanonSegment] = []
        out.reserveCapacity(input.count)
        var exact = SVGVec2.zero
        var rounded = SVGVec2.zero
        var exactStart = SVGVec2.zero
        var roundedStart = SVGVec2.zero

        for seg in input {
            switch seg {
                case .closePath:
                    out.append(.closePath)
                    exact = exactStart
                    rounded = roundedStart
                case .moveTo(let p):
                    let rp = roundPoint(p, digits: precision)
                    out.append(.moveTo(rp))
                    exact = p
                    rounded = rp
                    exactStart = p
                    roundedStart = rp
                case .lineTo(let p):
                    let rp = roundPoint(p, digits: precision)
                    out.append(.lineTo(rp))
                    exact = p
                    rounded = rp
                case .cubicTo(let c):
                    let re = roundPoint(c.end, digits: precision)
                    let d1 = controlDigits(control: c.c1, anchor: exact, roundedAnchor: rounded, precision: precision)
                    let d2 = controlDigits(control: c.c2, anchor: c.end, roundedAnchor: re, precision: precision)
                    out.append(
                        .cubicTo(
                            .init(
                                c1: roundPoint(c.c1, digits: d1),
                                c2: roundPoint(c.c2, digits: d2),
                                end: re,
                                d1: d1 > precision ? d1 : nil,
                                d2: d2 > precision ? d2 : nil
                            )
                        )
                    )
                    exact = c.end
                    rounded = re
                case .quadTo(let q):
                    let re = roundPoint(q.end, digits: precision)
                    let d1 = max(
                        controlDigits(control: q.c1, anchor: exact, roundedAnchor: rounded, precision: precision),
                        controlDigits(control: q.c1, anchor: q.end, roundedAnchor: re, precision: precision)
                    )
                    out.append(
                        .quadTo(.init(c1: roundPoint(q.c1, digits: d1), end: re, d1: d1 > precision ? d1 : nil))
                    )
                    exact = q.end
                    rounded = re
                case .arcTo(let a):
                    let pieces = roundArcOrSplit(
                        a,
                        exactStart: exact,
                        roundedStart: rounded,
                        precision: precision,
                        allowedError: allowedError
                    )
                    out.append(contentsOf: pieces)
                    exact = a.end
                    rounded = pieces.last?.endPoint ?? roundPoint(a.end, digits: precision)
            }
        }
        return out
    }

    public static func cleanup(_ input: [SVGCanonSegment], convertToZ: Bool = true) -> [SVGCanonSegment] {
        var out: [SVGCanonSegment] = []
        out.reserveCapacity(input.count)
        var cur = SVGVec2.zero
        var subStart = SVGVec2.zero
        var closed = false
        var dot = false
        var pendingMove: SVGCanonSegment?

        func endSubpath() {
            if dot, let pm = pendingMove {
                out.append(pm)
                out.append(.closePath)
            } else if dot, case .moveTo = out.last {
                out.append(.closePath)
            }
            dot = false
            pendingMove = nil
            if convertToZ, case .lineTo(let end) = out.last, end == subStart,
                out.count >= 2, !isMove(out[out.count - 2])
            {
                out[out.count - 1] = .closePath
            }
        }

        for seg in input {
            switch seg {
                case .moveTo(let p):
                    endSubpath()
                    let redundant = closed && p == subStart
                    if let last = out.last, isMove(last) { out.removeLast() }
                    if redundant { pendingMove = seg } else { out.append(seg) }
                    cur = p
                    subStart = p
                    closed = false
                case .closePath:
                    if let pm = pendingMove {
                        out.append(pm)
                        pendingMove = nil
                    }
                    if case .lineTo(let end) = out.last, end == subStart { out.removeLast() }
                    if let last = out.last, !isClose(last) { out.append(.closePath) }
                    dot = false
                    cur = subStart
                    closed = true
                default:
                    if isExactZero(seg, start: cur) {
                        if case .arcTo = seg { continue }
                        if closed, pendingMove == nil, let last = out.last, isClose(last) {
                            pendingMove = .moveTo(subStart)
                        }
                        if (out.last.map(isMove) ?? false) || pendingMove != nil { dot = true }
                        continue
                    }
                    pendingMove = nil
                    out.append(seg)
                    if let end = seg.endPoint { cur = end }
                    closed = false
            }
        }
        endSubpath()
        while let last = out.last, isMove(last) { out.removeLast() }
        return out
    }

    static func roundPoint(_ p: SVGVec2, digits: Int) -> SVGVec2 {
        SVGVec2(
            x: SVGGeometry.roundSymmetric(p.x, digits: digits),
            y: SVGGeometry.roundSymmetric(p.y, digits: digits)
        )
    }

    private static func controlDigits(
        control: SVGVec2,
        anchor: SVGVec2,
        roundedAnchor: SVGVec2,
        precision: Int
    ) -> Int {
        let orig = control - anchor
        guard abs(orig.x) + abs(orig.y) > 1e-12 else { return precision }
        let limit = SVGGeometry.maxTangentTurn * 0.5
        for digits in precision ..< (precision + 4) {
            let rounded = roundPoint(control, digits: digits) - roundedAnchor
            if abs(rounded.x) + abs(rounded.y) > 0, SVGGeometry.sameDirection(orig, rounded, limit: limit) {
                return digits
            }
        }
        return precision + 4
    }

    private static func isMove(_ seg: SVGCanonSegment) -> Bool {
        if case .moveTo = seg { return true }
        return false
    }

    private static func isClose(_ seg: SVGCanonSegment) -> Bool {
        if case .closePath = seg { return true }
        return false
    }

    private static func isExactZero(_ seg: SVGCanonSegment, start: SVGVec2) -> Bool {
        guard let end = seg.endPoint, end == start else { return false }
        switch seg {
            case .lineTo, .arcTo: return true
            case .quadTo(let q): return q.c1 == start
            case .cubicTo(let c): return c.c1 == start && c.c2 == start
            default: return false
        }
    }
}
