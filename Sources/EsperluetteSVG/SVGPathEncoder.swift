internal import Foundation

/// Globally optimal dynamic-programming SVG path `d` encoder (`SVGD.js` style):
/// chooses `H`/`V`, `S`/`T`, and absolute vs. relative per segment to minimize exact UTF-8 byte
/// length including omitted repeated command letters (`M`→`L`, `m`→`l`, `c`→`c`), `-`/`.`
/// separator elision, compact arc flags (`a1 1 0 0110 10`), and minimal number syntax.
public enum SVGPathEncoder {
    struct Form {
        let letter: UInt8
        let values: [String]
        let isArc: Bool
    }

    struct CandidatePair {
        let abs: Form
        let rel: Form
    }

    private struct EncodeState {
        var cur = SVGVec2.zero
        var subStart = SVGVec2.zero
        var lastCubicC2: SVGVec2?
        var lastCubicDigits: Int
        var lastQuadC1: SVGVec2?
        var lastQuadDigits: Int

        mutating func finishCubic(end: SVGVec2, c2: SVGVec2, digits: Int) {
            cur = end
            lastCubicC2 = c2
            lastCubicDigits = digits
            lastQuadC1 = nil
        }

        mutating func finishQuad(end: SVGVec2, c1: SVGVec2, digits: Int) {
            cur = end
            lastQuadC1 = c1
            lastQuadDigits = digits
            lastCubicC2 = nil
        }
    }

    public static func encode(_ segments: [SVGCanonSegment], precision: Int) -> String {
        guard !segments.isEmpty else { return "" }
        let candidates = buildCandidateForms(segments, precision: precision)
        let n = candidates.count
        guard n > 0 else { return "" }

        var costAbs = Array(repeating: Int.max, count: n)
        var costRel = Array(repeating: Int.max, count: n)
        var fromAbs = Array(repeating: 0, count: n)
        var fromRel = Array(repeating: 0, count: n)
        var pieceAbs = Array(repeating: "", count: n)
        var pieceRel = Array(repeating: "", count: n)

        for i in 0 ..< n {
            for k in 0 ..< 2 {
                let form = k == 0 ? candidates[i].abs : candidates[i].rel
                let prevLimit = i == 0 ? 1 : 2
                var bestCost = Int.max
                var bestPrev = 0
                var bestPiece = ""
                for j in 0 ..< prevLimit {
                    let prevCost = i == 0 ? 0 : (j == 0 ? costAbs[i - 1] : costRel[i - 1])
                    if prevCost == Int.max { continue }
                    let prevForm: Form? = i == 0 ? nil : (j == 0 ? candidates[i - 1].abs : candidates[i - 1].rel)
                    let piece = join(prev: prevForm, next: form)
                    let total = prevCost + piece.utf8.count
                    if total < bestCost || (total == bestCost && j == 1) {
                        bestCost = total
                        bestPrev = j
                        bestPiece = piece
                    }
                }
                if k == 0 {
                    costAbs[i] = bestCost
                    fromAbs[i] = bestPrev
                    pieceAbs[i] = bestPiece
                } else {
                    costRel[i] = bestCost
                    fromRel[i] = bestPrev
                    pieceRel[i] = bestPiece
                }
            }
        }

        var k = costRel[n - 1] <= costAbs[n - 1] ? 1 : 0
        var parts = Array(repeating: "", count: n)
        for i in stride(from: n - 1, through: 0, by: -1) {
            parts[i] = k == 0 ? pieceAbs[i] : pieceRel[i]
            k = k == 0 ? fromAbs[i] : fromRel[i]
        }
        return parts.joined()
    }

    private static func buildCandidateForms(_ segments: [SVGCanonSegment], precision: Int) -> [CandidatePair] {
        var pairs: [CandidatePair] = []
        pairs.reserveCapacity(segments.count)
        var st = EncodeState(lastCubicDigits: precision, lastQuadDigits: precision)
        for seg in segments {
            pairs.append(candidatePair(for: seg, state: &st, precision: precision))
        }
        return pairs
    }

    private static func candidatePair(
        for seg: SVGCanonSegment,
        state: inout EncodeState,
        precision: Int
    ) -> CandidatePair {
        switch seg {
            case .closePath:
                let z = Form(letter: UInt8(ascii: "z"), values: [], isArc: false)
                state.cur = state.subStart
                state.lastCubicC2 = nil
                state.lastQuadC1 = nil
                return CandidatePair(abs: z, rel: z)

            case .moveTo(let p):
                let pair = makePointPair(upper: "M", points: [(p, precision)], origin: state.cur)
                state.cur = p
                state.subStart = p
                state.lastCubicC2 = nil
                state.lastQuadC1 = nil
                return pair

            case .lineTo(let p):
                let pair = encodeLinePair(to: p, from: state.cur, precision: precision)
                state.cur = p
                state.lastCubicC2 = nil
                state.lastQuadC1 = nil
                return pair

            case .cubicTo(let c):
                let d1 = c.d1 ?? precision
                let d2 = c.d2 ?? precision
                let smooth = c.c1 == reflectedPoint(state.lastCubicC2, around: state.cur, digits: state.lastCubicDigits)
                let pair = makeCurvePair(
                    smooth: smooth,
                    letters: ("S", "C"),
                    leading: (c.c1, d1),
                    trailing: [(c.c2, d2), (c.end, precision)],
                    origin: state.cur
                )
                state.finishCubic(end: c.end, c2: c.c2, digits: d2)
                return pair

            case .quadTo(let q):
                let d1 = q.d1 ?? precision
                let smooth =
                    state.lastQuadC1.map {
                        q.c1 == reflectedPoint($0, around: state.cur, digits: state.lastQuadDigits)
                    } ?? false
                let pair = makeCurvePair(
                    smooth: smooth,
                    letters: ("T", "Q"),
                    leading: (q.c1, d1),
                    trailing: [(q.end, precision)],
                    origin: state.cur
                )
                state.finishQuad(end: q.end, c1: q.c1, digits: d1)
                return pair

            case .arcTo(let a):
                let pair = makeArcPair(a, cur: state.cur, precision: precision)
                state.cur = a.end
                state.lastCubicC2 = nil
                state.lastQuadC1 = nil
                return pair
        }
    }

    private static func makeCurvePair(
        smooth: Bool,
        letters: (UnicodeScalar, UnicodeScalar),
        leading: (SVGVec2, Int),
        trailing: [(SVGVec2, Int)],
        origin: SVGVec2
    ) -> CandidatePair {
        makePointPair(
            upper: smooth ? letters.0 : letters.1,
            points: smooth ? trailing : [leading] + trailing,
            origin: origin
        )
    }

    private static func reflectedPoint(_ prev: SVGVec2?, around cur: SVGVec2, digits: Int) -> SVGVec2 {
        guard let prev else { return cur }
        return SVGVec2(
            x: SVGGeometry.roundSymmetric(2 * cur.x - prev.x, digits: digits),
            y: SVGGeometry.roundSymmetric(2 * cur.y - prev.y, digits: digits)
        )
    }

    private static func encodeLinePair(to p: SVGVec2, from cur: SVGVec2, precision: Int) -> CandidatePair {
        if p.y == cur.y {
            return makeScalarPair(upper: "H", abs: [p.x], rel: [p.x - cur.x], digits: [precision])
        }
        if p.x == cur.x {
            return makeScalarPair(upper: "V", abs: [p.y], rel: [p.y - cur.y], digits: [precision])
        }
        return makePointPair(upper: "L", points: [(p, precision)], origin: cur)
    }

    private static func makePointPair(
        upper: UnicodeScalar,
        points: [(SVGVec2, Int)],
        origin: SVGVec2
    ) -> CandidatePair {
        var absVals: [Double] = []
        var relVals: [Double] = []
        var digits: [Int] = []
        absVals.reserveCapacity(points.count * 2)
        relVals.reserveCapacity(points.count * 2)
        digits.reserveCapacity(points.count * 2)
        for (pt, d) in points {
            absVals.append(pt.x)
            absVals.append(pt.y)
            relVals.append(pt.x - origin.x)
            relVals.append(pt.y - origin.y)
            digits.append(d)
            digits.append(d)
        }
        return makeScalarPair(upper: upper, abs: absVals, rel: relVals, digits: digits)
    }

    private static func makeScalarPair(
        upper: UnicodeScalar,
        abs: [Double],
        rel: [Double],
        digits: [Int]
    ) -> CandidatePair {
        let up = UInt8(upper.value)
        let lo = up + 32
        return CandidatePair(
            abs: Form(letter: up, values: zip(abs, digits).map { minifyNumber($0, digits: $1) }, isArc: false),
            rel: Form(letter: lo, values: zip(rel, digits).map { minifyNumber($0, digits: $1) }, isArc: false)
        )
    }

    private static func makeArcPair(_ a: SVGCanonSegment.Arc, cur: SVGVec2, precision: Int) -> CandidatePair {
        let rxS = a.rxText ?? minifyNumber(a.rx, digits: precision)
        let ryS = a.ryText ?? minifyNumber(a.ry, digits: precision)
        let rotS = a.rx == a.ry ? "0" : minifyNumber(a.rotation, digits: precision + 2)
        let prefix = [rxS, ryS, rotS, a.largeArc ? "1" : "0", a.sweep ? "1" : "0"]
        let absTail = [minifyNumber(a.end.x, digits: precision), minifyNumber(a.end.y, digits: precision)]
        let relTail = [
            minifyNumber(a.end.x - cur.x, digits: precision), minifyNumber(a.end.y - cur.y, digits: precision)
        ]
        return CandidatePair(
            abs: Form(letter: UInt8(ascii: "A"), values: prefix + absTail, isArc: true),
            rel: Form(letter: UInt8(ascii: "a"), values: prefix + relTail, isArc: true)
        )
    }
}
