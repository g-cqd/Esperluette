internal import CEsperluetteKernels
internal import Foundation

#if canImport(Accelerate)
    internal import Accelerate
#endif

/// Result of scanning a contiguous SoA polyline slice against a finite chord segment.
public struct SVGPolylineDeviation: Sendable, Hashable {
    public let maxDistanceSquared: Double
    public let splitIndex: Int
    public let firstTurnIndex: Int?
}

/// Analytic Green's theorem prefix sums for a batch of cubic Bézier curves.
public struct SVGCubicMomentPrefix: Sendable, Hashable {
    public let area: [Double]
    public let mx: [Double]
    public let my: [Double]
}

/// Result of batch Farin/Lachance degree-3 → degree-2 reduction.
public struct SVGCubicDegreeReduction: Sendable, Hashable {
    public let qx: [Double]
    public let qy: [Double]
    public let error: [Double]
}

/// Contiguous Structure-of-Arrays (SoA) batch of cubic Bézier control points for SIMD kernels.
public struct SVGCubicSoA: Sendable {
    public var x0: [Double] = []
    public var y0: [Double] = []
    public var x1: [Double] = []
    public var y1: [Double] = []
    public var x2: [Double] = []
    public var y2: [Double] = []
    public var x3: [Double] = []
    public var y3: [Double] = []

    public var count: Int { x0.count }

    public init(capacity: Int = 0) {
        if capacity > 0 {
            x0.reserveCapacity(capacity)
            y0.reserveCapacity(capacity)
            x1.reserveCapacity(capacity)
            y1.reserveCapacity(capacity)
            x2.reserveCapacity(capacity)
            y2.reserveCapacity(capacity)
            x3.reserveCapacity(capacity)
            y3.reserveCapacity(capacity)
        }
    }

    public mutating func append(p0: SVGVec2, p1: SVGVec2, p2: SVGVec2, p3: SVGVec2) {
        x0.append(p0.x)
        y0.append(p0.y)
        x1.append(p1.x)
        y1.append(p1.y)
        x2.append(p2.x)
        y2.append(p2.y)
        x3.append(p3.x)
        y3.append(p3.y)
    }
}

/// Safe Swift 6.4 bridge to `CEsperluetteKernels` (NEON / AVX2 / SSE2 / Scalar) and Darwin `Accelerate` (`vDSP`).
public enum SVGKernelDispatch {
    public static func polylineMaxDeviation(
        xs: [Double],
        ys: [Double],
        range: Range<Int>,
        chordStart: SVGVec2,
        chordEnd: SVGVec2,
        tolerance: Double,
        backend: SVGKernelBackend = .simd
    ) -> SVGPolylineDeviation {
        guard range.lowerBound < range.upperBound, xs.count == ys.count, range.upperBound <= xs.count else {
            return SVGPolylineDeviation(maxDistanceSquared: 0, splitIndex: range.lowerBound, firstTurnIndex: nil)
        }
        #if canImport(Accelerate)
            if backend == .accelerate && range.count >= 16 {
                return acceleratePolylineMaxDeviation(
                    xs: xs,
                    ys: ys,
                    range: range,
                    chordStart: chordStart,
                    chordEnd: chordEnd,
                    tolerance: tolerance
                )
            }
        #endif

        // SAFETY: `range.upperBound <= xs.count == ys.count` is verified above.
        let raw: esp_svg_polyline_dev_t = xs.withUnsafeBufferPointer { xBuf in
            ys.withUnsafeBufferPointer { yBuf in
                if backend == .scalar {
                    return unsafe esp_svg_polyline_max_dev_scalar(
                        xBuf.baseAddress,
                        yBuf.baseAddress,
                        range.lowerBound,
                        range.upperBound,
                        chordStart.x,
                        chordStart.y,
                        chordEnd.x,
                        chordEnd.y,
                        tolerance
                    )
                }
                return unsafe esp_svg_polyline_max_dev(
                    xBuf.baseAddress,
                    yBuf.baseAddress,
                    range.lowerBound,
                    range.upperBound,
                    chordStart.x,
                    chordStart.y,
                    chordEnd.x,
                    chordEnd.y,
                    tolerance
                )
            }
        }
        let turn: Int? = raw.first_turn_index < 0 ? nil : Int(raw.first_turn_index)
        return SVGPolylineDeviation(
            maxDistanceSquared: raw.max_dist_sq,
            splitIndex: Int(raw.split_index),
            firstTurnIndex: turn
        )
    }

    public static func cubicMomentPrefix(
        _ cubics: SVGCubicSoA,
        backend: SVGKernelBackend = .simd
    ) -> SVGCubicMomentPrefix {
        let (a, mx, my) = runCubicSoATriple(cubics, op: 0, backend: backend)
        return SVGCubicMomentPrefix(area: a, mx: mx, my: my)
    }

    public static func cubicDegreeReduceBatch(
        _ cubics: SVGCubicSoA,
        backend: SVGKernelBackend = .simd
    ) -> SVGCubicDegreeReduction {
        let (qx, qy, err) = runCubicSoATriple(cubics, op: 1, backend: backend)
        return SVGCubicDegreeReduction(qx: qx, qy: qy, error: err)
    }

    public static func evalCubicBatch(
        p0: SVGVec2,
        p1: SVGVec2,
        p2: SVGVec2,
        p3: SVGVec2,
        ts: [Double],
        backend: SVGKernelBackend = .simd
    ) -> (xs: [Double], ys: [Double]) {
        let count = ts.count
        guard count > 0 else { return ([], []) }
        var xs = Array(repeating: 0.0, count: count)
        var ys = Array(repeating: 0.0, count: count)
        let scalarFlag: Int32 = backend == .scalar ? 1 : 0
        // SAFETY: `ts`, `xs`, `ys` all have exact length `count`.
        ts.withUnsafeBufferPointer { tPtr in
            xs.withUnsafeMutableBufferPointer { xPtr in
                ys.withUnsafeMutableBufferPointer { yPtr in
                    unsafe esp_svg_cubic_eval_batch_mode(
                        scalarFlag,
                        p0.x,
                        p0.y,
                        p1.x,
                        p1.y,
                        p2.x,
                        p2.y,
                        p3.x,
                        p3.y,
                        tPtr.baseAddress,
                        count,
                        xPtr.baseAddress,
                        yPtr.baseAddress,
                        nil,
                        nil
                    )
                }
            }
        }
        return (xs, ys)
    }

    public static func circleMaxError(
        xs: [Double],
        ys: [Double],
        center: SVGVec2,
        radius: Double,
        backend: SVGKernelBackend = .simd
    ) -> Double {
        let n = min(xs.count, ys.count)
        guard n > 0 else { return 0 }
        #if canImport(Accelerate)
            if backend == .accelerate && n >= 8 {
                return accelerateCircleMaxError(xs: xs, ys: ys, count: n, center: center, radius: radius)
            }
        #endif
        // SAFETY: `n <= min(xs.count, ys.count)`.
        return xs.withUnsafeBufferPointer { xBuf in
            ys.withUnsafeBufferPointer { yBuf in
                if backend == .scalar {
                    return unsafe esp_svg_circle_max_err_scalar(
                        xBuf.baseAddress,
                        yBuf.baseAddress,
                        n,
                        center.x,
                        center.y,
                        radius
                    )
                }
                return unsafe esp_svg_circle_max_err(
                    xBuf.baseAddress,
                    yBuf.baseAddress,
                    n,
                    center.x,
                    center.y,
                    radius
                )
            }
        }
    }

    public static func symmetricHausdorff(
        ax: [Double],
        ay: [Double],
        bx: [Double],
        by: [Double],
        backend: SVGKernelBackend = .simd
    ) -> Double {
        let na = min(ax.count, ay.count)
        let nb = min(bx.count, by.count)
        guard na > 0, nb > 0 else { return 0 }
        let scalarFlag: Int32 = backend == .scalar ? 1 : 0
        // SAFETY: `na <= min(ax.count, ay.count)` and `nb <= min(bx.count, by.count)`.
        return ax.withUnsafeBufferPointer { axPtr in
            ay.withUnsafeBufferPointer { ayPtr in
                bx.withUnsafeBufferPointer { bxPtr in
                    by.withUnsafeBufferPointer { byPtr in
                        unsafe esp_svg_hausdorff_sym_mode(
                            scalarFlag,
                            axPtr.baseAddress,
                            ayPtr.baseAddress,
                            na,
                            bxPtr.baseAddress,
                            byPtr.baseAddress,
                            nb
                        )
                    }
                }
            }
        }
    }

    private static func runCubicSoATriple(
        _ cubics: SVGCubicSoA,
        op: Int32,
        backend: SVGKernelBackend
    ) -> ([Double], [Double], [Double]) {
        let n = cubics.count
        guard n > 0 else { return ([], [], []) }
        var o0 = Array(repeating: 0.0, count: n)
        var o1 = Array(repeating: 0.0, count: n)
        var o2 = Array(repeating: 0.0, count: n)
        let scalarFlag: Int32 = backend == .scalar ? 1 : 0

        // SAFETY: All 8 input SoA buffers and 3 output buffers have exact length `n`.
        cubics.x0.withUnsafeBufferPointer { bX0 in
            cubics.y0.withUnsafeBufferPointer { bY0 in
                cubics.x1.withUnsafeBufferPointer { bX1 in
                    cubics.y1.withUnsafeBufferPointer { bY1 in
                        cubics.x2.withUnsafeBufferPointer { bX2 in
                            cubics.y2.withUnsafeBufferPointer { bY2 in
                                cubics.x3.withUnsafeBufferPointer { bX3 in
                                    cubics.y3.withUnsafeBufferPointer { bY3 in
                                        o0.withUnsafeMutableBufferPointer { p0 in
                                            o1.withUnsafeMutableBufferPointer { p1 in
                                                o2.withUnsafeMutableBufferPointer { p2 in
                                                    unsafe esp_svg_cubic_triple_op(
                                                        op,
                                                        scalarFlag,
                                                        bX0.baseAddress,
                                                        bY0.baseAddress,
                                                        bX1.baseAddress,
                                                        bY1.baseAddress,
                                                        bX2.baseAddress,
                                                        bY2.baseAddress,
                                                        bX3.baseAddress,
                                                        bY3.baseAddress,
                                                        n,
                                                        p0.baseAddress,
                                                        p1.baseAddress,
                                                        p2.baseAddress
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        return (o0, o1, o2)
    }

    #if canImport(Accelerate)
        private static func acceleratePolylineMaxDeviation(
            xs: [Double],
            ys: [Double],
            range: Range<Int>,
            chordStart: SVGVec2,
            chordEnd: SVGVec2,
            tolerance: Double
        ) -> SVGPolylineDeviation {
            let count = range.count
            let dx = chordEnd.x - chordStart.x
            let dy = chordEnd.y - chordStart.y
            let len2 = dx * dx + dy * dy
            let invLen2 = len2 > 0 ? 1.0 / len2 : 0.0
            let len = sqrt(len2)

            let px = vDSP.add(-chordStart.x, xs[range])
            let py = vDSP.add(-chordStart.y, ys[range])
            let dot = vDSP.add(vDSP.multiply(dx, px), vDSP.multiply(dy, py))
            let t = vDSP.multiply(invLen2, dot)
            let c = vDSP.clip(t, to: 0.0 ... 1.0)
            let ex = vDSP.subtract(px, vDSP.multiply(dx, c))
            let ey = vDSP.subtract(py, vDSP.multiply(dy, c))
            let d2 = vDSP.add(vDSP.square(ex), vDSP.square(ey))
            let along = vDSP.multiply(len, t)

            let (maxIdx, maxVal) = vDSP.indexOfMaximum(d2)
            var turn: Int?
            var prevAlong = -Double.infinity
            for i in 0 ..< count {
                let a = along[i]
                if turn == nil && a < prevAlong - tolerance {
                    turn = range.lowerBound + i - 1
                    break
                }
                if a > prevAlong { prevAlong = a }
            }
            return SVGPolylineDeviation(
                maxDistanceSquared: maxVal,
                splitIndex: range.lowerBound + Int(maxIdx),
                firstTurnIndex: turn
            )
        }

        private static func accelerateCircleMaxError(
            xs: [Double],
            ys: [Double],
            count: Int,
            center: SVGVec2,
            radius: Double
        ) -> Double {
            let dx = vDSP.add(-center.x, xs[0 ..< count])
            let dy = vDSP.add(-center.y, ys[0 ..< count])
            let dist2 = vDSP.add(vDSP.square(dx), vDSP.square(dy))
            var dist = Array(repeating: 0.0, count: count)
            var n32 = Int32(count)
            unsafe vvsqrt(&dist, dist2, &n32)
            return vDSP.maximum(vDSP.absolute(vDSP.add(-radius, dist)))
        }
    #endif
}
