/// 2D point in SVG user-space coordinates.
public struct SVGPoint: Sendable, Hashable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Geometry & path builders for typed SVG elements (Fritsch–Carlson monotone cubics and
/// Visvalingam–Whyatt area-preserving polyline simplification from RFC-001 §5).
public enum SVGPath {
    /// Generates a closed downward-filled monotone Fritsch–Carlson cubic spline path (`M...C...Z`)
    /// with zero overshoot between data points.
    public static func monotoneArea(
        values: [Int],
        width: Double = 100,
        height: Double = 32,
        topPadding: Double = 4,
        bottomPadding: Double = 2,
        rounding: Double = 0.45
    ) -> String? {
        guard values.count >= 2 else { return nil }
        let peak = max(1, values.max() ?? 1)
        let n = values.count
        let usableH = max(1.0, height - topPadding - bottomPadding)
        let pts: [SVGPoint] = values.enumerated()
            .map { idx, val in
                let x = width * Double(idx) / Double(n - 1)
                let y = height - bottomPadding - usableH * (Double(val) / Double(peak))
                return SVGPoint(x: x, y: y)
            }
        return monotoneArea(points: pts, baselineY: height, width: width, rounding: rounding)
    }

    /// Generates a closed monotone Fritsch–Carlson cubic spline area path from explicit points.
    public static func monotoneArea(
        points pts: [SVGPoint],
        baselineY: Double,
        width: Double,
        rounding: Double = 0.45
    ) -> String? {
        let n = pts.count
        guard n >= 2 else { return nil }

        var slopes: [Double] = []
        slopes.reserveCapacity(n - 1)
        for i in 0 ..< (n - 1) {
            let dx = pts[i + 1].x - pts[i].x
            slopes.append(dx == 0 ? 0 : (pts[i + 1].y - pts[i].y) / dx)
        }

        var tangents = Array(repeating: 0.0, count: n)
        tangents[0] = slopes[0]
        tangents[n - 1] = slopes[n - 2]
        for i in 1 ..< (n - 1) {
            if slopes[i - 1] * slopes[i] <= 0 {
                tangents[i] = 0
            } else {
                tangents[i] = 0.5 * (slopes[i - 1] + slopes[i])
            }
        }
        for i in 0 ..< (n - 1) {
            if slopes[i] == 0 {
                tangents[i] = 0
                tangents[i + 1] = 0
            } else {
                let a = tangents[i] / slopes[i]
                let b = tangents[i + 1] / slopes[i]
                let h = (a * a + b * b).squareRoot()
                if h > 3.0 {
                    let scale = 3.0 / h
                    tangents[i] = scale * a * slopes[i]
                    tangents[i + 1] = scale * b * slopes[i]
                }
            }
        }

        var d = "M0,\(fmt(baselineY)) L\(fmt(pts[0].x)),\(fmt(pts[0].y))"
        for i in 0 ..< (n - 1) {
            let p0 = pts[i]
            let p1 = pts[i + 1]
            let dx = (p1.x - p0.x) / 3.0 * rounding
            d +=
                " C\(fmt(p0.x + dx)),\(fmt(p0.y + tangents[i] * dx))"
                + " \(fmt(p1.x - dx)),\(fmt(p1.y - tangents[i + 1] * dx))"
                + " \(fmt(p1.x)),\(fmt(p1.y))"
        }
        d += " L\(fmt(width)),\(fmt(baselineY)) Z"
        return d
    }

    /// Visvalingam–Whyatt area-preserving polyline simplification (`O(n^2)` exact for small icons/charts).
    public static func simplified(points: [SVGPoint], minTriangleArea: Double) -> [SVGPoint] {
        guard points.count > 2, minTriangleArea > 0 else { return points }
        var remaining = points
        while remaining.count > 2 {
            var smallestIdx = -1
            var smallestArea = Double.infinity
            for i in 1 ..< (remaining.count - 1) {
                let area = triangleArea(remaining[i - 1], remaining[i], remaining[i + 1])
                if area < smallestArea {
                    smallestArea = area
                    smallestIdx = i
                }
            }
            guard smallestIdx > 0, smallestArea < minTriangleArea else { break }
            remaining.remove(at: smallestIdx)
        }
        return remaining
    }

    private static func triangleArea(_ a: SVGPoint, _ b: SVGPoint, _ c: SVGPoint) -> Double {
        abs((a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y)) * 0.5)
    }

    public static func fmt(_ value: Double) -> String {
        let scaled = Int((value * 100.0).rounded())
        if scaled == 0 { return "0" }
        let sign = scaled < 0 ? "-" : ""
        let absVal = abs(scaled)
        let whole = absVal / 100
        let frac = absVal % 100
        if frac == 0 { return "\(sign)\(whole)" }
        if frac % 10 == 0 { return "\(sign)\(whole).\(frac / 10)" }
        return frac < 10 ? "\(sign)\(whole).0\(frac)" : "\(sign)\(whole).\(frac)"
    }
}
