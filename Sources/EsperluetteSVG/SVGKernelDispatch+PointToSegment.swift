internal import CEsperluetteKernels

extension SVGKernelDispatch {
    /// Division-free SIMD directed continuous point-to-segment Hausdorff squared distance
    /// with early branch-and-bound exit (`earlyExitSquared`).
    // swiftlint:disable:next function_parameter_count
    public static func directedPointToSegmentsSquared(
        queryXs: [Double],
        queryYs: [Double],
        segStartXs: [Double],
        segStartYs: [Double],
        segDXs: [Double],
        segDYs: [Double],
        segInvLenSq: [Double],
        earlyExitSquared: Double = .infinity,
        backend: SVGKernelBackend = .simd
    ) -> Double {
        let nq = min(queryXs.count, queryYs.count)
        let ns = min(
            segStartXs.count,
            min(segStartYs.count, min(segDXs.count, min(segDYs.count, segInvLenSq.count)))
        )
        guard nq > 0, ns > 0 else { return 0.0 }
        return queryXs.withUnsafeBufferPointer { qx in
            queryYs.withUnsafeBufferPointer { qy in
                segStartXs.withUnsafeBufferPointer { sx in
                    segStartYs.withUnsafeBufferPointer { sy in
                        segDXs.withUnsafeBufferPointer { dx in
                            segDYs.withUnsafeBufferPointer { dy in
                                segInvLenSq.withUnsafeBufferPointer { inv in
                                    if backend == .scalar {
                                        return unsafe esp_svg_directed_p2s_sq_scalar(
                                            qx.baseAddress,
                                            qy.baseAddress,
                                            nq,
                                            sx.baseAddress,
                                            sy.baseAddress,
                                            dx.baseAddress,
                                            dy.baseAddress,
                                            inv.baseAddress,
                                            ns,
                                            earlyExitSquared
                                        )
                                    }
                                    return unsafe esp_svg_directed_p2s_sq(
                                        qx.baseAddress,
                                        qy.baseAddress,
                                        nq,
                                        sx.baseAddress,
                                        sy.baseAddress,
                                        dx.baseAddress,
                                        dy.baseAddress,
                                        inv.baseAddress,
                                        ns,
                                        earlyExitSquared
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
