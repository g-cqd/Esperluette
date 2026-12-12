internal import Foundation

extension SVGCubicReducer {
    /// Hoschek (CAGD 1988) / Schneider (Graphics Gems I, 1990) tangent-constrained G¹ Newton
    /// parameter correction + least-squares handle refinement `(alpha0, alpha1)`.
    // swiftlint:disable:next function_parameter_count
    static func refineWithHoschekNewton(
        cubic initial: SVGGeometry.CubicSeg,
        startTangent t0: SVGVec2,
        endTangent t1: SVGVec2,
        model: SmoothRunModel,
        range: Range<Double>,
        eval: CurveDistanceEvaluator,
        accuracy: Double
    ) -> FitMatch? {
        let p0 = initial.p0
        let p3 = initial.p3
        let span = range.upperBound - range.lowerBound
        guard span > 1e-9 else { return nil }

        let kSamples = 7
        var samples: [SVGVec2] = []
        var params: [Double] = []
        samples.reserveCapacity(kSamples)
        params.reserveCapacity(kSamples)
        for i in 1 ... kSamples {
            let u = Double(i) / Double(kSamples + 1)
            samples.append(model.sample(range.lowerBound + u * span).point)
            params.append(u)
        }

        var current = initial
        let acc2 = accuracy * accuracy

        for _ in 0 ..< 2 {
            for i in 0 ..< kSamples {
                let u = params[i]
                let q = evalPoint(current, u)
                let d1 = evalFirstDeriv(current, u)
                let d2 = evalSecondDeriv(current, u)
                let diff = q - samples[i]
                let num = diff.dot(d1)
                let den = d1.dot(d1) + diff.dot(d2)
                if abs(den) > 1e-12 {
                    params[i] = min(0.99, max(0.01, u - num / den))
                }
            }

            var c00 = 0.0
            var c01 = 0.0
            var c11 = 0.0
            var x0 = 0.0
            var x1 = 0.0
            for i in 0 ..< kSamples {
                let u = params[i]
                let omt = 1.0 - u
                let b0 = omt * omt * omt
                let b1 = 3.0 * omt * omt * u
                let b2 = 3.0 * omt * u * u
                let b3 = u * u * u
                let a1 = t0 * b1
                let a2 = t1 * (-b2)
                c00 += a1.dot(a1)
                c01 += a1.dot(a2)
                c11 += a2.dot(a2)
                let base = p0 * (b0 + b1) + p3 * (b2 + b3)
                let tmp = samples[i] - base
                x0 += a1.dot(tmp)
                x1 += a2.dot(tmp)
            }
            let det = c00 * c11 - c01 * c01
            guard abs(det) > 1e-12 else { return nil }
            let alpha0 = (c11 * x0 - c01 * x1) / det
            let alpha1 = (c00 * x1 - c01 * x0) / det
            let chord = (p3 - p0).length
            guard alpha0 > 0.0, alpha1 > 0.0, alpha0 <= chord * 1.25, alpha1 <= chord * 1.25 else {
                return nil
            }
            current = SVGGeometry.CubicSeg(
                p0: p0,
                p1: p0 + t0 * alpha0,
                p2: p3 - t1 * alpha1,
                p3: p3
            )
            if let err2 = eval.evaluate(cubic: current, accuracy: accuracy), err2 < acc2 {
                return FitMatch(cubic: current, errorSquared: err2)
            }
        }
        return nil
    }

    @inline(__always)
    private static func evalPoint(_ c: SVGGeometry.CubicSeg, _ t: Double) -> SVGVec2 {
        let u = 1.0 - t
        return c.p0 * (u * u * u) + c.p1 * (3.0 * u * u * t) + c.p2 * (3.0 * u * t * t) + c.p3 * (t * t * t)
    }

    @inline(__always)
    private static func evalFirstDeriv(_ c: SVGGeometry.CubicSeg, _ t: Double) -> SVGVec2 {
        let u = 1.0 - t
        return (c.p1 - c.p0) * (3.0 * u * u) + (c.p2 - c.p1) * (6.0 * u * t) + (c.p3 - c.p2) * (3.0 * t * t)
    }

    @inline(__always)
    private static func evalSecondDeriv(_ c: SVGGeometry.CubicSeg, _ t: Double) -> SVGVec2 {
        let u = 1.0 - t
        return (c.p2 - c.p1 * 2.0 + c.p0) * (6.0 * u) + (c.p3 - c.p2 * 2.0 + c.p1) * (6.0 * t)
    }
}
