public import AemiCSS
internal import AemiCSSOptimizer
internal import AemiDigest
internal import AemiHTML
internal import AemiKernel

/// Precompiled, immutable `AemiCSS` theme bundle for live `Ampersand` apps.
///
/// Compiles and compacts a `StyleSheet` **once** at server boot against the declared UI tokens
/// (and any dynamic classes), guaranteeing:
/// 1. **Zero per-request CSS parsing/optimization overhead**,
/// 2. **Strict class-map coherence** between CSS, SSR HTML, and compiled client JS, and
/// 3. **Optional CSP-hashed inline critical CSS** (``cspStyleHash`` + ``inlineStyleTagBytes``)
///    eliminating the external stylesheet round-trip with zero `unsafe-inline`.
public struct AmpersandThemeBundle: Sendable {
    /// Compiled, dead-rule-pruned CSS text emitted by `AemiCSSOptimizer`.
    public let cssText: String
    /// Pre-encoded UTF-8 bytes of ``cssText`` for zero-copy HTTP responses via ``AmpersandHTTP``.
    public let cssBytes: [UInt8]
    /// Mapping from each `AemiCSS.CSSClass` token to its final (optionally compacted) class name.
    public let classMap: [CSSClass: String]
    /// First 10 hexadecimal characters of the SHA-256 digest of ``cssBytes``, suitable for immutable cache-busting filenames.
    public let sha256HexPrefix: String
    /// Exact SHA-256 CSP hash token (`'sha256-...'`) authorizing `<style>cssText</style>` under strict `style-src`.
    public let cspStyleHash: String
    /// Pre-encoded `<style>...</style>` UTF-8 bytes for `AmpersandDocument.render(..., inlineCSS: true)`.
    public let inlineStyleTagBytes: [UInt8]

    /// Compiles and compacts `styleSheet` once using `AemiCSSOptimizer`, preserving all `tokens`
    /// and descendant rules targeting standard HTML5 elements inside them.
    ///
    /// Pass every `CSSClass` referenced in static HTML or toggled dynamically by ``LiveToggle``
    /// and ``LiveList`` (for example, `MyTheme.allTokens`).
    ///
    /// - Parameters:
    ///   - styleSheet: Layered `AemiCSS.StyleSheet` describing the app's styles.
    ///   - tokens: Class tokens that must survive dead-rule pruning and receive deterministic mappings.
    ///   - compactClasses: When `true` (default), rewrites verbose class names to compact identifiers.
    /// - Returns: An immutable ``AmpersandThemeBundle`` caching CSS text, UTF-8 bytes, compacted class mappings, and SHA-256 hashes.
    public static func compile(
        _ styleSheet: StyleSheet,
        tokens: [CSSClass],
        compactClasses: Bool = true
    ) -> Self {
        let flat = styleSheet.flattened()
        let classAttr = Set(tokens.map(\.name)).sorted().joined(separator: " ")
        let witnessHTML =
            "<!doctype html><html><body><div class=\"\(classAttr)\"><div class=\"\(classAttr)\">"
            + "<h1></h1><h2></h2><h3></h3><h4></h4><p></p><span></span><a></a><code></code>"
            + "<ul><li></li></ul><form><label><input><select><option></option></select><textarea></textarea><button></button></label></form>"
            + "<table><thead><tr><th class=\"\(classAttr)\"></th></tr></thead><tbody><tr><td class=\"\(classAttr)\"></td></tr></tbody></table>"
            + "<dialog class=\"\(classAttr)\"></dialog><canvas></canvas><svg></svg></div></div></body></html>"
        let doc = HTMLParser.parse(Array(witnessHTML.utf8))
        let opt = AemiCSSOptimizer.optimize(
            flat,
            documents: [("/", doc)],
            options: CSSOptimizationOptions(
                pruneUnusedRules: true,
                pruneUnusedVariables: true,
                factorDeclarations: true,
                bundling: .sharedOnly,
                compactClasses: compactClasses
            )
        )
        let text = opt.sharedCSS ?? ""
        let bytes = Array(text.utf8)
        let digest = ContentDigest.sha256(bytes)
        let b64 = String(decoding: Base64.encode(digest), as: UTF8.self)
        let hex = String(ContentDigest.sha256Hex(bytes).prefix(10))
        var styleTag: [UInt8] = Array("<style>".utf8)
        styleTag.append(contentsOf: bytes)
        styleTag.append(contentsOf: "</style>".utf8)
        return Self(
            cssText: text,
            cssBytes: bytes,
            classMap: opt.classMap,
            sha256HexPrefix: hex,
            cspStyleHash: "'sha256-\(b64)'",
            inlineStyleTagBytes: styleTag
        )
    }

    /// Resolves a `CSSClass` token to its compacted name (or original name if uncompacted).
    public func className(_ token: CSSClass) -> String {
        classMap[token] ?? token.name
    }

    /// Resolves multiple `CSSClass` tokens into a space-delimited `class="..."` attribute value.
    public func classNames(_ tokens: CSSClass...) -> String {
        tokens.map { className($0) }.joined(separator: " ")
    }
}

// MARK: - Concise AemiCSS DX Ergonomics for Dense Interactive Apps

extension CSSLayoutValue.GridTrack {
    /// Concise fractional track shorthand: `.fr(1.5)` instead of `.length(1.5.fr)`.
    public static func fr(_ value: Double) -> Self { .length(value.fr) }
    /// Concise pixel track shorthand: `.px(310)` instead of `.length(310.px)`.
    public static func px(_ value: Double) -> Self { .length(value.px) }
    /// Concise rem track shorthand: `.rem(18)` instead of `.length(18.rem)`.
    public static func rem(_ value: Double) -> Self { .length(value.rem) }
}

extension CSSTypographyValue.FontFamily {
    /// Clean system UI sans-serif font stack.
    public static var uiSans: Self { .stack([.systemUI, .appleSystem, .sansSerif]) }
    /// Clean tabular monospace font stack.
    public static var uiMono: Self { .stack([.uiMonospace, .monospace]) }
}
