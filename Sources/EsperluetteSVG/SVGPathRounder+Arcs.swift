internal import Foundation

extension SVGPathRounder {
    static func roundArc(
        _ arc: SVGCanonSegment.Arc,
        exactStart: SVGVec2,
        roundedStart: SVGVec2,
        precision: Int,
        allowedError: Double
    ) -> SVGCanonSegment.Arc? {
        let re = roundPoint(arc.end, digits: precision)
        let rRot = SVGGeometry.roundSymmetric(arc.rotation, digits: precision + 2)
        guard let origCP = SVGArcMath.centerParameters(start: exactStart, arc: arc) else {
            return SVGCanonSegment.Arc(
                rx: SVGGeometry.roundSymmetric(arc.rx, digits: precision),
                ry: SVGGeometry.roundSymmetric(arc.ry, digits: precision),
                rotation: rRot,
                largeArc: arc.largeArc,
                sweep: arc.sweep,
                end: re
            )
        }

        let targetPts = [0.25, 0.5, 0.75].map { SVGArcMath.point(on: origCP, t: $0) }
        let origTans = SVGGeometry.segmentTangents(.arcTo(arc), start: exactStart)

        func fits(_ cand: SVGCanonSegment.Arc, maxErr: Double = allowedError) -> Bool {
            guard let cp = SVGArcMath.centerParameters(start: roundedStart, arc: cand) else { return false }
            let ct = SVGGeometry.segmentTangents(.arcTo(cand), start: roundedStart)
            guard SVGGeometry.sameDirection(origTans.start, ct.start),
                SVGGeometry.sameDirection(origTans.end, ct.end)
            else { return false }
            for (idx, t) in [0.25, 0.5, 0.75].enumerated()
            where SVGArcMath.point(on: cp, t: t).distance(to: targetPts[idx]) > maxErr {
                return false
            }
            return true
        }

        // Semicircle trick: renderers scale up radii <= half chord, so r=1 saves bytes ONLY when
        // it fits within a strict 25% share of allowedError (never distorting slightly elliptical rings).
        if abs(arc.rx - arc.ry) <= 1e-9 * max(1.0, arc.rx) {
            let half = re.distance(to: roundedStart) * 0.5
            if half > 0 {
                let tiny = half >= 1.0 ? 1.0 : pow(10.0, floor(log10(half)))
                let txt = SVGPathEncoder.minifyNumber(tiny, digits: nil)
                let semi = SVGCanonSegment.Arc(
                    rx: tiny,
                    ry: tiny,
                    rotation: 0,
                    largeArc: arc.largeArc,
                    sweep: arc.sweep,
                    end: re,
                    rxText: txt,
                    ryText: txt
                )
                if fits(semi, maxErr: allowedError * 0.25) { return semi }
            }
        }

        for digits in 0 ... (precision + 5) {
            let rx = SVGGeometry.roundSymmetric(arc.rx, digits: digits)
            let ry = SVGGeometry.roundSymmetric(arc.ry, digits: digits)
            guard rx > 0, ry > 0 else { continue }
            var cand = SVGCanonSegment.Arc(
                rx: rx,
                ry: ry,
                rotation: rRot,
                largeArc: arc.largeArc,
                sweep: arc.sweep,
                end: re
            )
            if fits(cand) {
                if digits != precision {
                    cand.rxText = SVGPathEncoder.minifyNumber(rx, digits: digits)
                    cand.ryText = SVGPathEncoder.minifyNumber(ry, digits: digits)
                }
                return cand
            }
        }
        return nil
    }

    static func roundArcOrSplit(
        _ arc: SVGCanonSegment.Arc,
        exactStart: SVGVec2,
        roundedStart: SVGVec2,
        precision: Int,
        allowedError: Double
    ) -> [SVGCanonSegment] {
        if let single = roundArc(
            arc,
            exactStart: exactStart,
            roundedStart: roundedStart,
            precision: precision,
            allowedError: allowedError
        ) {
            return [.arcTo(single)]
        }

        if let cp = SVGArcMath.centerParameters(start: exactStart, arc: arc) {
            for parts in 2 ... 4 {
                var pieces: [SVGCanonSegment] = []
                var sx = exactStart
                var rsx = roundedStart
                var ok = true
                for k in 1 ... parts {
                    let endPt = k == parts ? arc.end : SVGArcMath.point(on: cp, t: Double(k) / Double(parts))
                    let sub = SVGCanonSegment.Arc(
                        rx: cp.rx,
                        ry: cp.ry,
                        rotation: arc.rotation,
                        largeArc: abs(cp.deltaAngle / Double(parts)) > .pi,
                        sweep: arc.sweep,
                        end: endPt
                    )
                    guard
                        let rSub = roundArc(
                            sub,
                            exactStart: sx,
                            roundedStart: rsx,
                            precision: precision,
                            allowedError: allowedError
                        )
                    else {
                        ok = false
                        break
                    }
                    pieces.append(.arcTo(rSub))
                    sx = endPt
                    rsx = rSub.end
                }
                if ok { return pieces }
            }
        }

        let cubics = SVGArcMath.toCubics(start: exactStart, arc: arc)
        return cubics.map { c in
            .cubicTo(
                .init(
                    c1: roundPoint(c.c1, digits: precision),
                    c2: roundPoint(c.c2, digits: precision),
                    end: roundPoint(c.end, digits: precision)
                )
            )
        }
    }
}
