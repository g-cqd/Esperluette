internal import Foundation

extension SVGPathRewriter {
    /// Detects closed axis-aligned elliptical or circular subpaths (e.g., 4-cubic Apple SF Symbol
    /// globe rings where `rx = 162.92, ry = 162.72`) BEFORE `SVGCubicReducer` can distort them,
    /// collapsing them into 2 exact elliptical half-arcs verified directly against the original subpath.
    public static func collapseClosedEllipses(
        _ segments: [SVGCanonSegment],
        tolerance: Double,
        backend: SVGKernelBackend = .simd
    ) -> [SVGCanonSegment] {
        let subpaths = SVGErrorVerifier.splitSubpaths(segments)
        guard !subpaths.isEmpty else { return segments }
        var out: [SVGCanonSegment] = []
        out.reserveCapacity(segments.count)

        for sub in subpaths {
            if let ell = detectAxisAlignedEllipse(in: sub, tolerance: tolerance, backend: backend) {
                out.append(contentsOf: ell.twoArcSegments())
            } else {
                out.append(contentsOf: sub)
            }
        }
        return out
    }

    public struct AxisEllipse: Sendable, Hashable {
        public let center: SVGVec2
        public let rx: Double
        public let ry: Double
        public let sweep: Bool

        public var isCircle: Bool {
            abs(rx - ry) <= 1e-6 * max(1.0, max(rx, ry))
        }

        public func twoArcSegments() -> [SVGCanonSegment] {
            let left = SVGVec2(x: center.x - rx, y: center.y)
            let right = SVGVec2(x: center.x + rx, y: center.y)
            return [
                .moveTo(right),
                .arcTo(.init(rx: rx, ry: ry, rotation: 0, largeArc: false, sweep: sweep, end: left)),
                .arcTo(.init(rx: rx, ry: ry, rotation: 0, largeArc: false, sweep: sweep, end: right)),
                .closePath
            ]
        }
    }

    /// Analytically fits an axis-aligned ellipse `(cx, cy, rx, ry)` to a closed subpath and verifies
    /// two-sided symmetric Hausdorff error `<= tolerance` directly against the original curve.
    public static func detectAxisAlignedEllipse(
        in subpath: [SVGCanonSegment],
        tolerance: Double,
        backend: SVGKernelBackend = .simd
    ) -> AxisEllipse? {
        guard SVGErrorVerifier.isClosedSubpath(subpath, tolerance: tolerance) else { return nil }

        // Require at least one curve/arc segment (don't turn a small 4-sided diamond into an ellipse).
        let hasCurve = subpath.contains {
            switch $0 {
                case .cubicTo, .quadTo, .arcTo: return true
                default: return false
            }
        }
        guard hasCurve else { return nil }

        let bounds = SVGGeometry.exactBounds(of: subpath)
        let rx = bounds.width * 0.5
        let ry = bounds.height * 0.5
        guard rx > tolerance * 2.0, ry > tolerance * 2.0 else { return nil }
        let center = SVGVec2(x: bounds.minX + rx, y: bounds.minY + ry)

        // Fast algebraic Sampson-distance prefilter on sampled points before full Hausdorff check.
        let cloud = SVGErrorVerifier.samplePath(
            subpath,
            discretizationEps: max(1e-3, tolerance * 0.2),
            backend: backend
        )
        guard cloud.count >= 16 else { return nil }
        let invRx2 = 1.0 / (rx * rx)
        let invRy2 = 1.0 / (ry * ry)
        for i in 0 ..< cloud.count {
            let dx = cloud.xs[i] - center.x
            let dy = cloud.ys[i] - center.y
            let f = dx * dx * invRx2 + dy * dy * invRy2 - 1.0
            let gx = 2.0 * dx * invRx2
            let gy = 2.0 * dy * invRy2
            let g = hypot(gx, gy)
            if g > 1e-12, abs(f) / g > tolerance * 1.35 { return nil }
        }

        // Preserve original winding direction (critical for compound-path fill-rule cutouts!).
        let area = SVGErrorVerifier.signedArea(of: subpath, backend: backend)
        guard abs(area) > 1e-6 else { return nil }
        let sweep = area > 0

        // Snap to exact circle only when `|rx - ry| <= 0.25 * tolerance` (keeps elliptical rings exact).
        let candidate: AxisEllipse =
            if abs(rx - ry) <= tolerance * 0.25 {
                AxisEllipse(center: center, rx: 0.5 * (rx + ry), ry: 0.5 * (rx + ry), sweep: sweep)
            } else {
                AxisEllipse(center: center, rx: rx, ry: ry, sweep: sweep)
            }

        let err = SVGErrorVerifier.symmetricHausdorff(
            original: subpath,
            candidate: candidate.twoArcSegments(),
            discretizationEps: max(1e-4, tolerance * 0.15),
            backend: backend
        )
        if err <= tolerance { return candidate }

        // If snapped circle drifted past tolerance, retry exact `(rx, ry)` ellipse.
        if candidate.isCircle && abs(rx - ry) > 1e-9 {
            let exact = AxisEllipse(center: center, rx: rx, ry: ry, sweep: sweep)
            let exactErr = SVGErrorVerifier.symmetricHausdorff(
                original: subpath,
                candidate: exact.twoArcSegments(),
                discretizationEps: max(1e-4, tolerance * 0.15),
                backend: backend
            )
            if exactErr <= tolerance { return exact }
        }
        return nil
    }
}
