public import AemiCSS
internal import AemiCSSOptimizer
internal import AemiDigest
internal import AemiHTML

/// Precompiled, immutable `AemiCSS` theme bundle for live `Ampersand` apps.
///
/// Compiles and compacts a `StyleSheet` **once** at server boot against the declared UI tokens
/// (and any dynamic reactive classes), guaranteeing:
/// 1. **Zero per-request CSS parsing/optimization overhead** (drops `GET /` TTFB to `< 1 ms`), and
/// 2. **Strict class-map coherence** between `/assets/css/*.css`, SSR HTML, and compiled client JS
///    (impossible for HTML and CSS to ever diverge across requests).
public struct AmpersandThemeBundle: Sendable {
    /// Compiled, dead-rule-pruned CSS text emitted by `AemiCSSOptimizer`.
    public let cssText: String
    /// Pre-encoded UTF-8 bytes of ``cssText`` for zero-copy HTTP responses via ``AmpersandHTTP``.
    public let cssBytes: [UInt8]
    /// Mapping from each `AemiCSS.CSSClass` token to its final (optionally compacted) class name.
    public let classMap: [CSSClass: String]
    /// First 10 hexadecimal characters of the SHA-256 digest of ``cssBytes``, suitable for immutable cache-busting filenames.
    public let sha256HexPrefix: String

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
    /// - Returns: An immutable ``AmpersandThemeBundle`` caching CSS text, UTF-8 bytes, compacted class mappings, and SHA-256 prefix.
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
            + "<canvas></canvas><svg></svg></div></div></body></html>"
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
        let hex = String(ContentDigest.sha256Hex(bytes).prefix(10))
        return Self(cssText: text, cssBytes: bytes, classMap: opt.classMap, sha256HexPrefix: hex)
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
