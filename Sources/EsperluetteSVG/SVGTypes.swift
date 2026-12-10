internal import Foundation

/// 2D Euclidean point or vector in SVG user-space coordinates.
public struct SVGVec2: Sendable, Hashable {
    public var x: Double
    public var y: Double

    public static let zero = SVGVec2(x: 0, y: 0)

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static func + (lhs: SVGVec2, rhs: SVGVec2) -> SVGVec2 {
        SVGVec2(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: SVGVec2, rhs: SVGVec2) -> SVGVec2 {
        SVGVec2(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func * (lhs: SVGVec2, rhs: Double) -> SVGVec2 {
        SVGVec2(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    public static func * (lhs: Double, rhs: SVGVec2) -> SVGVec2 {
        SVGVec2(x: lhs * rhs.x, y: lhs * rhs.y)
    }

    public var lengthSquared: Double { x * x + y * y }
    public var length: Double { hypot(x, y) }

    public func dot(_ other: SVGVec2) -> Double { x * other.x + y * other.y }
    public func cross(_ other: SVGVec2) -> Double { x * other.y - y * other.x }
    public func distance(to other: SVGVec2) -> Double { hypot(x - other.x, y - other.y) }
    public func distanceSquared(to other: SVGVec2) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return dx * dx + dy * dy
    }

    public func lerp(_ other: SVGVec2, t: Double) -> SVGVec2 {
        SVGVec2(x: x + (other.x - x) * t, y: y + (other.y - y) * t)
    }
}

/// Exact axis-aligned bounding box in SVG user units.
public struct SVGBounds: Sendable, Hashable {
    public var minX: Double
    public var minY: Double
    public var maxX: Double
    public var maxY: Double

    public static let empty = SVGBounds(
        minX: .infinity,
        minY: .infinity,
        maxX: -.infinity,
        maxY: -.infinity
    )

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }

    public var isEmpty: Bool { minX > maxX || minY > maxY }
    public var width: Double { isEmpty ? 0 : maxX - minX }
    public var height: Double { isEmpty ? 0 : maxY - minY }
    public var maxDimension: Double { max(width, height) }

    public mutating func include(_ point: SVGVec2) {
        if point.x < minX { minX = point.x }
        if point.y < minY { minY = point.y }
        if point.x > maxX { maxX = point.x }
        if point.y > maxY { maxY = point.y }
    }
}

/// Canonical absolute path segment (all shorthands expanded to explicit control points).
public enum SVGCanonSegment: Sendable, Hashable {
    case moveTo(SVGVec2)
    case lineTo(SVGVec2)
    case cubicTo(Cubic)
    case quadTo(Quad)
    case arcTo(Arc)
    case closePath

    public struct Cubic: Sendable, Hashable {
        public var c1: SVGVec2
        public var c2: SVGVec2
        public var end: SVGVec2
        public var d1: Int?
        public var d2: Int?

        public init(c1: SVGVec2, c2: SVGVec2, end: SVGVec2, d1: Int? = nil, d2: Int? = nil) {
            self.c1 = c1
            self.c2 = c2
            self.end = end
            self.d1 = d1
            self.d2 = d2
        }
    }

    public struct Quad: Sendable, Hashable {
        public var c1: SVGVec2
        public var end: SVGVec2
        public var d1: Int?

        public init(c1: SVGVec2, end: SVGVec2, d1: Int? = nil) {
            self.c1 = c1
            self.end = end
            self.d1 = d1
        }
    }

    public struct Arc: Sendable, Hashable {
        public var rx: Double
        public var ry: Double
        public var rotation: Double
        public var largeArc: Bool
        public var sweep: Bool
        public var end: SVGVec2
        public var rxText: String?
        public var ryText: String?

        public init(
            rx: Double,
            ry: Double,
            rotation: Double,
            largeArc: Bool,
            sweep: Bool,
            end: SVGVec2,
            rxText: String? = nil,
            ryText: String? = nil
        ) {
            self.rx = abs(rx)
            self.ry = abs(ry)
            self.rotation = rotation
            self.largeArc = largeArc
            self.sweep = sweep
            self.end = end
            self.rxText = rxText
            self.ryText = ryText
        }
    }

    public var endPoint: SVGVec2? {
        switch self {
            case .moveTo(let p), .lineTo(let p): return p
            case .cubicTo(let c): return c.end
            case .quadTo(let q): return q.end
            case .arcTo(let a): return a.end
            case .closePath: return nil
        }
    }

    /// Number of coordinate/control points represented by this segment.
    public var pointCount: Int {
        switch self {
            case .moveTo, .lineTo, .arcTo: return 1
            case .quadTo: return 2
            case .cubicTo: return 3
            case .closePath: return 0
        }
    }
}

/// Hardware execution backend for numerical curve & polyline kernels.
public enum SVGKernelBackend: String, Sendable, Hashable, CaseIterable {
    /// C11 SIMD intrinsics: ARM64 NEON (`float64x2_t` FMA), x86-64 AVX2 (`__m256d`) / SSE2 (`__m128d`).
    case simd
    /// Apple `Accelerate` (`vDSP`) vectorized `Double` routines on Darwin, falling back to `.simd` on Linux.
    case accelerate
    /// Pure C scalar reference backend (for differential verification & benchmarking).
    case scalar
}

/// Precision mode for SVG coordinate rounding.
public enum SVGPrecision: Sendable, Hashable {
    /// Scale-relative precision: `3 + round(log10(24 / maxDimension))`, matching `SVGD.js`.
    case auto
    /// Fixed number of decimal places (`0 ... 10`).
    case fixed(Int)
}

/// Named optimization presets trading off geometric tolerance vs. byte/point reduction.
public enum SVGOptimizePreset: String, Sendable, Hashable, CaseIterable {
    /// Scale-relative auto precision (~0.0035% of viewBox). Near-lossless (>= 99.9% pixel match).
    case tight
    /// Pareto-optimal sweet spot: 0.06% of viewBox + optimal knot DP + zero-compounding verification.
    /// Captures ~95% of aggressive savings while staying strictly >= 99.85% pixel match across icons.
    case crisp
    /// 0.15% of viewBox + optimal knot DP: maximum point reduction (~-22% pts, -43% bytes) for web icons.
    case balanced

    /// Scale-relative tolerance fraction of document `max(width, height)` (`nil` uses `10^-precision`).
    public var relativeTolerance: Double? {
        switch self {
            case .tight: return nil
            case .crisp: return 0.00035
            case .balanced: return 0.0015
        }
    }
}

/// Configuration for SVG path and document optimization.
public struct SVGOptimizeOptions: Sendable, Hashable {
    public var precision: SVGPrecision = .auto
    /// Maximum geometric deviation in user units (`nil` derives from `relativeTolerance` or `10^-precision`).
    public var tolerance: Double?
    /// Optional scale-relative tolerance fraction of `viewBox` max dimension (e.g. `0.0006` for `.crisp`).
    public var relativeTolerance: Double?
    /// Enable Raph Levien (`kurbo`) moment-matching smooth cubic run reduction (merges N cubics → K < N).
    public var reduceCurves: Bool = true
    /// Enable optimal subdivision search (`fit_to_bezpath_opt` style) instead of fast adaptive midpoint split.
    public var optimalSubdivision: Bool = false
    /// Enable bounded monotone Douglas–Peucker polyline vertex reduction.
    public var simplifyPolylines: Bool = true
    /// Enable exact Farin/Lachance cubic → quadratic degree reduction.
    public var convertToQuadratic: Bool = true
    /// Enable circular arc fitting across single cubics and multi-cubic runs + consecutive arc merging.
    public var makeArcs: Bool = true
    /// Arc radial error multiplier relative to tolerance (default `2.5`).
    public var arcThreshold: Double = 2.5
    /// Arc radial error cap as percentage of radius (default `0.5` = 0.5%).
    public var arcTolerancePercent: Double = 0.5
    /// Straighten flat cubics, quadratics, and arcs into lines within tolerance.
    public var straightCurves: Bool = true
    /// Convert `<rect>`, `<line>`, `<polygon>`, `<polyline>` to paths when shorter.
    public var convertShapesToPaths: Bool = true
    /// Reverse-detect native SVG 2 primitives (`<circle>`, `<ellipse>`, `<rect rx>`, `<line>`,
    /// concentric stroked `<circle>`/`<rect>`) from `<path>` geometry when verified within tolerance.
    public var recoverPrimitives: Bool = true
    /// Prefer semantic SVG 2 primitives over `<path>` even when byte length is within a few bytes.
    public var preferPrimitives: Bool = false
    /// Quantization-aware SIMD lattice snapping (`±1 ULP` coordinate descent on rounded control points).
    public var latticeSnap: Bool = true
    /// Use exact Imai–Iri / local-Fréchet shortest-path DP on polyline runs (`n <= 256`).
    public var exactPolylineDP: Bool = true
    /// Run optimization passes until output converges (up to `maxPasses`).
    public var maxPasses: Int = 2
    /// Preserve vertices (disables polyline merging — safe for `marker-mid`).
    public var preserveVertices: Bool = false
    /// Hardware kernel backend for SIMD/Accelerate/Scalar benchmarking & dispatch.
    public var backend: SVGKernelBackend = .simd

    public init(
        precision: SVGPrecision = .auto,
        tolerance: Double? = nil,
        optimalSubdivision: Bool = false,
        backend: SVGKernelBackend = .simd
    ) {
        self.precision = precision
        self.tolerance = tolerance
        self.optimalSubdivision = optimalSubdivision
        self.backend = backend
    }

    public static func preset(
        _ preset: SVGOptimizePreset,
        backend: SVGKernelBackend = .simd
    ) -> SVGOptimizeOptions {
        var opts = SVGOptimizeOptions(
            precision: .auto,
            tolerance: nil,
            optimalSubdivision: preset != .tight,
            backend: backend
        )
        opts.relativeTolerance = preset.relativeTolerance
        return opts
    }

    func resolvedPrecisionAndTolerance(
        segments: [SVGCanonSegment],
        referenceSize: Double?
    ) -> (size: Double, precision: Int, tolerance: Double) {
        let size = referenceSize ?? SVGGeometry.exactBounds(of: segments).maxDimension
        let prec = SVGGeometry.resolvePrecision(precision, maxDimension: size)
        let tol: Double =
            if let explicit = tolerance {
                explicit
            } else if let rel = relativeTolerance, size > 0 {
                max(pow(10.0, Double(-prec)), size * rel)
            } else {
                pow(10.0, Double(-prec))
            }
        return (size, prec, tol)
    }
}

/// Metrics produced by path or document optimization (machine-first reporting).
public struct SVGOptimizationStats: Sendable, Hashable, Codable {
    public let originalBytes: Int
    public let optimizedBytes: Int
    public let originalCommands: Int
    public let optimizedCommands: Int
    public let originalPoints: Int
    public let optimizedPoints: Int
    public let pathCount: Int

    public var bytesSaved: Int { originalBytes - optimizedBytes }
    public var pointsRemoved: Int { originalPoints - optimizedPoints }
    public var commandsRemoved: Int { originalCommands - optimizedCommands }
    public var byteReductionRatio: Double {
        originalBytes > 0 ? Double(bytesSaved) / Double(originalBytes) : 0
    }
    public var pointReductionRatio: Double {
        originalPoints > 0 ? Double(pointsRemoved) / Double(originalPoints) : 0
    }

    public init(
        originalBytes: Int,
        optimizedBytes: Int,
        originalCommands: Int,
        optimizedCommands: Int,
        originalPoints: Int,
        optimizedPoints: Int,
        pathCount: Int = 1
    ) {
        self.originalBytes = originalBytes
        self.optimizedBytes = optimizedBytes
        self.originalCommands = originalCommands
        self.optimizedCommands = optimizedCommands
        self.originalPoints = originalPoints
        self.optimizedPoints = optimizedPoints
        self.pathCount = pathCount
    }
}
