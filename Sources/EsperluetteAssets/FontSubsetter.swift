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

    public func thin(
        specs: [FontThinningSpec],
        harvester: CodepointHarvester
    ) async throws(FontSubsetError) -> [ThinnedFont] {
        let ranges = harvester.unicodeRangeArgument
        var results: [ThinnedFont] = []
        results.reserveCapacity(specs.count)
        for spec in specs {
            let bytes = try await runner.subset(
                sourcePath: spec.sourcePath,
                unicodeRanges: ranges,
                pinnedAxes: spec.pinnedAxes
            )
            let hash = ContentDigest.sha256Hex(bytes).prefix(10)
            let slug = spec.family.lowercased().replacingSpacesWithHyphens()
            let publicPath = "\(publicPrefix)/\(slug)-\(spec.style).\(hash).woff2"
            results.append(ThinnedFont(spec: spec, publicPath: publicPath, bytes: bytes))
        }
        return results
    }
}

extension String {
    fileprivate func replacingSpacesWithHyphens() -> String {
        map { $0 == " " ? "-" : $0 }.reduce(into: "") { $0.append($1) }
    }
}
