internal import Foundation

/// Numerically stable low-degree real polynomial solvers (quadratic, cubic, quartic)
/// used by Raph Levien's moment-matching cubic fitter and Tiller–Hanson normal-ray intersection.
public enum SVGPolySolver {
    /// Solves `c2 * x^2 + c1 * x + c0 = 0`, returning all finite real roots.
    public static func solveQuadratic(c0: Double, c1: Double, c2: Double) -> [Double] {
        let eps = 1e-12
        let scale = max(abs(c0), max(abs(c1), abs(c2)))
        if abs(c2) <= eps * max(1.0, scale) {
            if abs(c1) <= eps * max(1.0, scale) { return [] }
            let r = -c0 / c1
            return r.isFinite ? [r] : []
        }
        let disc = c1 * c1 - 4.0 * c2 * c0
        if disc < 0 {
            return disc > -1e-12 * c1 * c1 ? [-0.5 * c1 / c2] : []
        }
        let s = sqrt(disc)
        // Citardauq form avoids catastrophic cancellation when |c1| >> sqrt(|4*c2*c0|).
        let q = -0.5 * (c1 + (c1 >= 0 ? s : -s))
        if abs(q) <= 1e-18 {
            return [0.0]
        }
        let r0 = q / c2
        let r1 = c0 / q
        if abs(r0 - r1) <= 1e-14 { return [r0] }
        return [r0, r1]
    }

    /// Solves `c3 * x^3 + c2 * x^2 + c1 * x + c0 = 0`, returning all finite real roots.
    public static func solveCubic(c0: Double, c1: Double, c2: Double, c3: Double) -> [Double] {
        let eps = 1e-12
        let scale = max(max(abs(c0), abs(c1)), max(abs(c2), abs(c3)))
        if abs(c3) <= eps * max(1.0, scale) {
            return solveQuadratic(c0: c0, c1: c1, c2: c2)
        }
        let a = c2 / c3
        let b = c1 / c3
        let c = c0 / c3
        let third = 1.0 / 3.0
        let a3 = a * third
        let p = b - a * a3
        let q = 2.0 * a3 * a3 * a3 - a3 * b + c
        let disc = 0.25 * q * q + (p * third) * (p * third) * (p * third)

        if disc > 0 {
            let sd = sqrt(disc)
            let u = cbrt(-0.5 * q + sd)
            let v = cbrt(-0.5 * q - sd)
            return [u + v - a3]
        }
        if abs(p) <= 1e-14 {
            return [cbrt(-q) - a3]
        }
        let r = sqrt(-p * third)
        let cosPhi = max(-1.0, min(1.0, (-0.5 * q) / (r * r * r)))
        let phi = acos(cosPhi) * third
        let twoR = 2.0 * r
        let step = 2.0 * .pi * third
        return [
            twoR * cos(phi) - a3,
            twoR * cos(phi + step) - a3,
            twoR * cos(phi + 2.0 * step) - a3
        ]
    }

    /// Factors monic quartic `x^4 + a*x^3 + b*x^2 + c*x + d` into candidate real roots
    /// (plus real parts of near-real complex conjugate pairs, matching `kurbo`'s `cubic_fit`).
    public static func solveQuarticCandidates(a: Double, b: Double, c: Double, d: Double) -> [Double] {
        // Depress x = y - a/4 -> y^4 + p*y^2 + q*y + r = 0
        let a4 = 0.25 * a
        let a2 = a * a
        let p = b - 0.375 * a2
        let q = c - 0.5 * a * b + 0.125 * a2 * a
        let r = d - a4 * c + 0.0625 * a2 * b - (3.0 / 256.0) * a2 * a2

        var roots: [Double] = []
        if abs(q) <= 1e-12 {
            // Biquadratic y^4 + p*y^2 + r = 0
            for z in solveQuadratic(c0: r, c1: p, c2: 1.0) {
                if z >= 0 {
                    let s = sqrt(z)
                    roots.append(s - a4)
                    roots.append(-s - a4)
                } else {
                    roots.append(-a4)
                }
            }
            return roots
        }

        // Resolvent cubic: z^3 + 2p*z^2 + (p^2 - 4r)*z - q^2 = 0 (z = s^2 > 0)
        let resRoots = solveCubic(c0: -(q * q), c1: p * p - 4.0 * r, c2: 2.0 * p, c3: 1.0)
        guard let z = resRoots.max(), z > 0 else { return [] }
        let s = sqrt(z)
        let halfP = 0.5 * (p + z)
        let qOver2S = 0.5 * q / s

        // Two quadratic factors: (y^2 + s*y + halfP - q/(2s)) and (y^2 - s*y + halfP + q/(2s))
        for (qc1, qc0) in [(s, halfP - qOver2S), (-s, halfP + qOver2S)] {
            let qr = solveQuadratic(c0: qc0, c1: qc1, c2: 1.0)
            if qr.isEmpty {
                roots.append(-0.5 * qc1 - a4)
            } else {
                for y in qr { roots.append(y - a4) }
            }
        }
        return roots
    }

    /// Evaluates a root of `f(x) = 0` on `[lo, hi]` (`f(lo) <= 0 <= f(hi)`) via bisection-guarded secant.
    public static func solveBracketed(
        lo: Double,
        hi: Double,
        tolerance: Double = 1e-6,
        maxIterations: Int = 24,
        _ f: (Double) -> Double
    ) -> Double {
        var a = lo
        var b = hi
        var fa = f(a)
        var fb = f(b)
        if abs(fa) <= tolerance { return a }
        if abs(fb) <= tolerance { return b }
        for _ in 0 ..< maxIterations {
            if b - a <= tolerance { break }
            let mid = 0.5 * (a + b)
            let denom = fb - fa
            var cand = mid
            if abs(denom) > 1e-14 {
                let s = a - fa * (b - a) / denom
                let margin = 0.1 * (b - a)
                if s > a + margin && s < b - margin { cand = s }
            }
            let fc = f(cand)
            if abs(fc) <= tolerance { return cand }
            if (fa <= 0 && fc <= 0) || (fa >= 0 && fc >= 0) {
                a = cand
                fa = fc
            } else {
                b = cand
                fb = fc
            }
        }
        return 0.5 * (a + b)
    }
}
