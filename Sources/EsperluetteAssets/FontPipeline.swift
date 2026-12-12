internal import AemiDigest
internal import AemiIO

/// Configuration for thinning a single font face during a site build.
public struct FontThinningSpec: Sendable, Hashable {
    public let family: String
    public let sourcePath: String
    public let weight: String
    public let style: String
    /// Variable axes to pin to a single value (e.g. `["wdth": 100]` on SF Pro to drop ~4× bytes
    /// while keeping `wght` and `opsz` variable).
    public let pinnedAxes: [String: Double]
    /// When `false`, the font sits behind `-apple-system` and should NOT emit a `<link rel="preload">`
    /// (Google MWG `optimize-preload-priority`: Apple devices download 0 KB).
    public let preload: Bool

    public init(
        family: String,
        sourcePath: String,
        weight: String = "1 1000",
        style: String = "normal",
        pinnedAxes: [String: Double] = [:],
        preload: Bool = false
    ) {
        self.family = family
        self.sourcePath = sourcePath
        self.weight = weight
        self.style = style
        self.pinnedAxes = pinnedAxes
        self.preload = preload
    }
}

/// Output of thinning one font face: content-hashed WOFF2 bytes + `@font-face` CSS rule.
public struct ThinnedFont: Sendable, Hashable {
    public let spec: FontThinningSpec
    public let publicPath: String
    public let bytes: [UInt8]

    public init(spec: FontThinningSpec, publicPath: String, bytes: [UInt8]) {
        self.spec = spec
        self.publicPath = publicPath
        self.bytes = bytes
    }

    /// Emits a zero-CLS `@font-face` rule (`font-display: swap`).
    public var fontFaceRule: String {
        "@font-face{font-family:\"\(spec.family)\";src:url(\"\(publicPath)\") format(\"woff2\");"
            + "font-weight:\(spec.weight);font-style:\(spec.style);font-display:swap}"
    }
}

/// Errors thrown during font subsetting.
public enum FontSubsetError: Error, Sendable, Equatable {
    case toolUnavailable(String)
    case subsetFailed(exitCode: Int32, stderr: String)
    case ioFailed(String)
}

/// Narrow seam for invoking a font subsetter (`hb-subset` on SFNT or `pyftsubset` on WOFF2/SFNT),
/// enabling deterministic unit testing without spawning external tools.
public protocol FontSubsetRunner: Sendable {
    func subset(
        sourcePath: String,
        unicodeRanges: String,
        pinnedAxes: [String: Double]
    ) async throws(FontSubsetError) -> [UInt8]
}

/// Coordinates default-on font thinning across a site's font specs using harvested codepoints.
public struct FontPipeline: Sendable {
    private let runner: any FontSubsetRunner
    private let publicPrefix: String

    public init(runner: any FontSubsetRunner, publicPrefix: String = "/assets/fonts") {
        self.runner = runner
        self.publicPrefix = publicPrefix
    }

    /// Extracts SFNT `head` + `hhea` + `OS/2` vertical metrics from a TTF/OTF font binary so
    /// `@font-face` fallback descriptors (`ascent-override`, `descent-override`, `line-gap-override`,
    /// `size-adjust`) can guarantee 0.000 CLS across macOS, Linux, Windows, and Android.
    public struct FallbackMetrics: Sendable, Hashable {
        public let ascentOverridePercent: Double
        public let descentOverridePercent: Double
        public let lineGapOverridePercent: Double
        public let sizeAdjustPercent: Double

        public init(
            ascentOverridePercent: Double,
            descentOverridePercent: Double,
            lineGapOverridePercent: Double,
            sizeAdjustPercent: Double = 100.0
        ) {
            self.ascentOverridePercent = ascentOverridePercent
            self.descentOverridePercent = descentOverridePercent
            self.lineGapOverridePercent = lineGapOverridePercent
            self.sizeAdjustPercent = sizeAdjustPercent
        }

        /// Parses `head` (`unitsPerEm`) and `hhea` (`ascent`, `descent`, `lineGap`) tables from raw
        /// uncompressed TrueType/OpenType SFNT bytes. Returns `nil` for WOFF2 or malformed input.
        public static func parseSFNT(_ bytes: [UInt8]) -> Self? {
            guard bytes.count >= 12 else { return nil }
            let numTables = Int((UInt16(bytes[4]) << 8) | UInt16(bytes[5]))
            guard bytes.count >= 12 + numTables * 16 else { return nil }

            var headOff: Int?
            var hheaOff: Int?
            for i in 0 ..< numTables {
                let rec = 12 + i * 16
                let tag = String(decoding: bytes[rec ..< (rec + 4)], as: UTF8.self)
                let off =
                    (Int(bytes[rec + 8]) << 24) | (Int(bytes[rec + 9]) << 16)
                    | (Int(bytes[rec + 10]) << 8) | Int(bytes[rec + 11])
                if tag == "head" { headOff = off }
                if tag == "hhea" { hheaOff = off }
            }
            guard let head = headOff, let hhea = hheaOff,
                head + 20 <= bytes.count, hhea + 10 <= bytes.count
            else {
                return nil
            }
            let upm = Double((UInt16(bytes[head + 18]) << 8) | UInt16(bytes[head + 19]))
            guard upm > 0 else { return nil }
            let rawAsc = Int16(bitPattern: (UInt16(bytes[hhea + 4]) << 8) | UInt16(bytes[hhea + 5]))
            let rawDesc = Int16(bitPattern: (UInt16(bytes[hhea + 6]) << 8) | UInt16(bytes[hhea + 7]))
            let rawGap = Int16(bitPattern: (UInt16(bytes[hhea + 8]) << 8) | UInt16(bytes[hhea + 9]))
            return Self(
                ascentOverridePercent: (Double(rawAsc) / upm) * 100.0,
                descentOverridePercent: (Double(abs(Int(rawDesc))) / upm) * 100.0,
                lineGapOverridePercent: (Double(max(0, Int(rawGap))) / upm) * 100.0,
                sizeAdjustPercent: 100.0
            )
        }

        /// Emits a zero-CLS fallback `@font-face` rule calibrated to match this webfont's vertical metrics.
        public func fallbackFontFaceCSS(aliasFamily: String, localFallback: String = "Arial") -> String {
            let descriptors: [(String, Double)] = [
                ("ascent-override", ascentOverridePercent),
                ("descent-override", descentOverridePercent),
                ("line-gap-override", lineGapOverridePercent),
                ("size-adjust", sizeAdjustPercent)
            ]
            let metrics = descriptors.map { "\($0.0):\(Self.formatPct($0.1))%" }.joined(separator: ";")
            return "@font-face{font-family:'\(aliasFamily)';src:local('\(localFallback)');\(metrics)}"
        }

        private static func formatPct(_ value: Double) -> String {
            let bp = Int((value * 100.0).rounded())
            let whole = bp / 100
            let frac = abs(bp % 100)
            guard frac > 0 else { return "\(whole)" }
            return frac % 10 == 0 ? "\(whole).\(frac / 10)" : "\(whole).\(frac < 10 ? "0\(frac)" : "\(frac)")"
        }
    }

    public func thin(
        specs: [FontThinningSpec],
        harvester: CodepointHarvester
    ) async throws(FontSubsetError) -> [ThinnedFont] {
        let ranges = harvester.unicodeRangeArgument
        let runner = self.runner
        let publicPrefix = self.publicPrefix
        guard !specs.isEmpty else { return [] }

        do {
            return try await withThrowingTaskGroup(of: (Int, ThinnedFont).self) { group in
                for (index, spec) in specs.enumerated() {
                    group.addTask {
                        let bytes = try await runner.subset(
                            sourcePath: spec.sourcePath,
                            unicodeRanges: ranges,
                            pinnedAxes: spec.pinnedAxes
                        )
                        let hash = ContentDigest.sha256Hex(bytes).prefix(10)
                        let slug = spec.family.lowercased().replacingSpacesWithHyphens()
                        let publicPath = "\(publicPrefix)/\(slug)-\(spec.style).\(hash).woff2"
                        return (index, ThinnedFont(spec: spec, publicPath: publicPath, bytes: bytes))
                    }
                }
                var ordered = [ThinnedFont?](repeating: nil, count: specs.count)
                for try await (idx, font) in group {
                    ordered[idx] = font
                }
                return ordered.compactMap(\.self)
            }
        } catch let error as FontSubsetError {
            throw error
        } catch {
            throw FontSubsetError.subsetFailed(exitCode: -1, stderr: String(describing: error))
        }
    }
}

extension String {
    fileprivate func replacingSpacesWithHyphens() -> String {
        map { $0 == " " ? "-" : $0 }.reduce(into: "") { $0.append($1) }
    }
}
