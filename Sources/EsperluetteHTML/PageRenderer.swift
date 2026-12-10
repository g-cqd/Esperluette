public import AemiCSS
internal import AemiDigest
internal import AemiKernel
public import EsperluetteCSS
public import EsperluetteCore

/// Strategy for delivering a page's linked CSS.
public enum CSSDelivery: Sendable, Hashable {
    /// Inline `<style>` when CSS is at most `inlineThresholdBytes`, else link external hashed file.
    case automatic(inlineThresholdBytes: Int = 8192)
    /// Always emit inline `<style>` (computes SHA-256 CSP source hash).
    case inline
    /// Always emit external content-hashed stylesheet `/assets/s.<hash>.css`.
    case external(pathPrefix: String = "/assets")
}

/// Complete rendered output of a single ``Page``.
public struct RenderedPage: Sendable, Hashable {
    public let html: String
    public let markdown: String
    public let linkedCSS: LinkedStyleSheet
    public let externalCSSPath: String?
    public let styleCSPHash: String?
    public let externalLinks: [String]
    public let aemiComponentStyles: [AemiCSS.StyleSheet]

    public init(
        html: String,
        markdown: String,
        linkedCSS: LinkedStyleSheet,
        externalCSSPath: String?,
        styleCSPHash: String?,
        externalLinks: [String],
        aemiComponentStyles: [AemiCSS.StyleSheet] = []
    ) {
        self.html = html
        self.markdown = markdown
        self.linkedCSS = linkedCSS
        self.externalCSSPath = externalCSSPath
        self.styleCSPHash = styleCSPHash
        self.externalLinks = externalLinks
        self.aemiComponentStyles = aemiComponentStyles
    }
}

/// Renders a ``Page`` in two passes:
/// 1. Walks the view tree to emit body HTML, collect co-located ``StyleSheet``s and used
///    ``StyleToken``s, and produce a Markdown twin.
/// 2. Links, tree-shakes, deduplicates, minifies, and (in `.release`) compacts CSS via ``CSSLinker``,
///    then wraps the full HTML5 document with metadata, `hreflang`, and CSP-hashed inline/external CSS.
public enum PageRenderer {
    public static func render<P: Page>(
        _ page: P,
        scope: RenderScope,
        baseStyles: [CSSRule] = [],
        cssDelivery: CSSDelivery = .automatic()
    ) -> RenderedPage {
        var session = RenderSession()
        if !baseStyles.isEmpty {
            session.preferences.contribute(StyleSheetPreferenceKey.self, value: baseStyles)
        }
        ViewRenderer.render(page.body, into: &session, scope: scope)

        let rules = session.preferences.value(for: StyleSheetPreferenceKey.self)
        let used = session.preferences.value(for: UsedTokensPreferenceKey.self)
        let linked = CSSLinker.link(
            rules: rules,
            usedTokens: used,
            mode: scope.mode,
            compactor: session.compactor
        )

        let (inlineStyle, externalPath, cspHash) = resolveCSS(linked.css, delivery: cssDelivery)
        let headExtras = session.preferences.value(for: HeadPreferenceKey.self)
        return assembleDocument(
            metadata: page.metadata,
            route: scope.route,
            bodyHTML: session.html.string,
            bodyMarkdown: session.markdown,
            linkedCSS: linked,
            inlineCSS: inlineStyle,
            externalCSSPath: externalPath,
            cspHash: cspHash,
            headExtras: headExtras,
            externalLinks: session.externalLinks
        )
    }

    /// Renders a ``Page`` using pre-optimized `AemiCSS` outputs (shared external stylesheet,
    /// per-page inline CSS, and frequency-compacted ``CSSClass`` map).
    public static func renderWithAemiCSS<P: Page>(
        _ page: P,
        scope: RenderScope,
        cssClassMap: [CSSClass: String] = [:],
        externalCSSPath: String? = nil,
        inlineCSS: String? = nil
    ) -> RenderedPage {
        var session = RenderSession(cssClassMap: cssClassMap)
        ViewRenderer.render(page.body, into: &session, scope: scope)

        let contributedRules = session.preferences.value(for: StyleSheetPreferenceKey.self)
        var combinedInline = inlineCSS ?? ""
        if !contributedRules.isEmpty {
            let used = session.preferences.value(for: UsedTokensPreferenceKey.self)
            let extra = CSSLinker.link(
                rules: contributedRules,
                usedTokens: used,
                mode: scope.mode,
                compactor: session.compactor
            )
            if !extra.css.isEmpty {
                combinedInline += extra.css
            }
        }

        let effectiveInline = combinedInline.isEmpty ? nil : combinedInline
        let cspHash = effectiveInline.map { cspSHA256(ContentDigest.sha256(Array($0.utf8))) }
        let linked = LinkedStyleSheet(
            css: effectiveInline ?? "",
            prunedRuleCount: 0,
            mergedSelectorCount: 0,
            classMap: [:]
        )
        return assembleDocument(
            metadata: page.metadata,
            route: scope.route,
            bodyHTML: session.html.string,
            bodyMarkdown: session.markdown,
            linkedCSS: linked,
            inlineCSS: effectiveInline,
            externalCSSPath: externalCSSPath,
            cspHash: cspHash,
            headExtras: session.preferences.value(for: HeadPreferenceKey.self),
            externalLinks: session.externalLinks,
            aemiComponentStyles: session.aemiComponentStyles
        )
    }

    // swiftlint:disable:next function_parameter_count
    private static func assembleDocument(
        metadata: PageMetadata,
        route: RouteContext,
        bodyHTML: String,
        bodyMarkdown: String,
        linkedCSS: LinkedStyleSheet,
        inlineCSS: String?,
        externalCSSPath: String?,
        cspHash: String?,
        headExtras: [HeadContribution],
        externalLinks: [String],
        aemiComponentStyles: [AemiCSS.StyleSheet] = []
    ) -> RenderedPage {
        var doc = HTMLWriter(capacity: bodyHTML.utf8.count + (inlineCSS?.utf8.count ?? 0) + 1024)
        doc.appendRaw("<!doctype html>")
        doc.element("html", attributes: [("lang", route.locale.code)]) { htmlWriter in
            writeHead(
                into: &htmlWriter,
                metadata: metadata,
                route: route,
                inlineCSS: inlineCSS,
                externalCSSPath: externalCSSPath,
                contributions: headExtras
            )
            htmlWriter.element("body") { bodyWriter in
                bodyWriter.appendRaw(SVGDeduplicator.deduplicate(bodyHTML))
            }
        }
        return RenderedPage(
            html: doc.string,
            markdown: buildMarkdownTwin(metadata: metadata, body: bodyMarkdown),
            linkedCSS: linkedCSS,
            externalCSSPath: externalCSSPath,
            styleCSPHash: cspHash,
            externalLinks: externalLinks,
            aemiComponentStyles: aemiComponentStyles
        )
    }

    private static func resolveCSS(
        _ css: String,
        delivery: CSSDelivery
    ) -> (inline: String?, externalPath: String?, cspHash: String?) {
        guard !css.isEmpty else { return (nil, nil, nil) }
        let cssBytes = Array(css.utf8)
        let digest = ContentDigest.sha256(cssBytes)

        switch delivery {
            case .inline:
                return (css, nil, cspSHA256(digest))
            case .external(let prefix):
                let shortHex = ContentDigest.sha256Hex(cssBytes).prefix(10)
                return (nil, "\(prefix)/s.\(shortHex).css", nil)
            case .automatic(let threshold):
                if cssBytes.count <= threshold {
                    return (css, nil, cspSHA256(digest))
                }
                let shortHex = ContentDigest.sha256Hex(cssBytes).prefix(10)
                return (nil, "/assets/s.\(shortHex).css", nil)
        }
    }

    private static func cspSHA256(_ digest: [UInt8]) -> String {
        let encoded = String(decoding: Base64.encode(digest), as: UTF8.self)
        return "'sha256-\(encoded)'"
    }

    // swiftlint:disable:next function_parameter_count
    private static func writeHead(
        into writer: inout HTMLWriter,
        metadata: PageMetadata,
        route: RouteContext,
        inlineCSS: String?,
        externalCSSPath: String?,
        contributions: [HeadContribution]
    ) {
        writer.element("head") { head in
            let canonical = "\(route.siteBaseURL)\(metadata.canonicalPath ?? route.path)"
            writeMetaTags(metadata, canonical: canonical, into: &head)
            let staticLinks: [[(String, String?)]] = [
                [("rel", "canonical"), ("href", canonical)],
                [("rel", "icon"), ("href", "/favicon.svg"), ("type", "image/svg+xml")],
                [("rel", "icon"), ("href", "/favicon.ico"), ("sizes", "32x32")],
                [("rel", "apple-touch-icon"), ("href", "/apple-touch-icon.png")],
                [("rel", "sitemap"), ("type", "application/xml"), ("href", "/sitemap.xml")]
            ]
            for attrs in staticLinks {
                head.element("link", attributes: attrs)
            }
            if !route.path.hasSuffix(".html") {
                let mdHref = markdownHref(forRoute: route.path)
                head.element(
                    "link",
                    attributes: [("rel", "alternate"), ("type", "text/markdown"), ("href", mdHref)]
                )
            }
            for (locale, altPath) in route.alternateLocales.sorted(by: { $0.key.code < $1.key.code }) {
                head.element(
                    "link",
                    attributes: [
                        ("rel", "alternate"), ("hreflang", locale.code), ("href", "\(route.siteBaseURL)\(altPath)")
                    ]
                )
            }
            if let externalCSSPath {
                head.element("link", attributes: [("rel", "stylesheet"), ("href", externalCSSPath)])
            }
            if let inlineCSS {
                head.element("style") { $0.appendRaw(inlineCSS) }
            }
            for payload in metadata.jsonLD {
                head.element("script", attributes: [("type", "application/ld+json")]) {
                    $0.appendRaw(payload)
                }
            }
            writeContributions(contributions, into: &head)
        }
    }

    private static func markdownHref(forRoute route: String) -> String {
        let trimmed = route.drop(while: { $0 == "/" }).reversed().drop(while: { $0 == "/" }).reversed()
        return trimmed.isEmpty ? "/index.md" : "/\(String(trimmed)).md"
    }

    private static func writeMetaTags(_ metadata: PageMetadata, canonical: String, into head: inout HTMLWriter) {
        head.element("meta", attributes: [("charset", "utf-8")])
        head.element("meta", attributes: [("name", "viewport"), ("content", "width=device-width, initial-scale=1")])
        head.element("title") { $0.appendEscapedText(metadata.title) }
        var pairs: [(String, String, String)] = [
            ("name", "description", metadata.description),
            ("property", "og:type", metadata.openGraphType),
            ("property", "og:title", metadata.title),
            ("property", "og:description", metadata.description),
            ("property", "og:url", canonical)
        ]
        if let robots = metadata.robots { pairs.append(("name", "robots", robots)) }
        if let ogImage = metadata.openGraphImage {
            pairs.append(("property", "og:image", ogImage))
            pairs.append(("property", "og:image:width", "1200"))
            pairs.append(("property", "og:image:height", "630"))
            pairs.append(("name", "twitter:card", "summary_large_image"))
        }
        for (attr, key, value) in pairs {
            head.element("meta", attributes: [(attr, key), ("content", value)])
        }
    }

    private static func writeContributions(_ contributions: [HeadContribution], into head: inout HTMLWriter) {
        for item in contributions {
            switch item {
                case .meta(let name, let content):
                    head.element("meta", attributes: [("name", name), ("content", content)])
                case .link(let rel, let href, let type, let hreflang):
                    var attrs: [(String, String?)] = [("rel", rel), ("href", href)]
                    if let type { attrs.append(("type", type)) }
                    if let hreflang { attrs.append(("hreflang", hreflang)) }
                    head.element("link", attributes: attrs)
                case .jsonLD(let payload):
                    head.element("script", attributes: [("type", "application/ld+json")]) {
                        $0.appendRaw(payload)
                    }
            }
        }
    }

    /// `# title`, a `> description` blockquote, then the normalized body. Body H1s equal to the title are
    /// dropped and any other is demoted to `##`, so the twin has exactly one H1.
    private static func buildMarkdownTwin(metadata: PageMetadata, body: String) -> String {
        let normalized = MarkdownTwinEmitter.normalize(body, title: metadata.title)
        var parts = ["# \(metadata.title)"]
        let description = trimWhitespace(metadata.description)
        if !description.isEmpty { parts.append("> \(description)") }
        let trimmed = trimWhitespace(normalized)
        if !trimmed.isEmpty { parts.append(trimmed) }
        return parts.joined(separator: "\n\n") + "\n"
    }

    private static func trimWhitespace(_ text: String) -> String {
        let utf8 = text.utf8
        guard let start = utf8.firstIndex(where: { !isASCIIWhitespace($0) }) else { return "" }
        var end = utf8.endIndex
        while end > start {
            let prev = utf8.index(before: end)
            if !isASCIIWhitespace(utf8[prev]) { break }
            end = prev
        }
        return String(decoding: utf8[start ..< end], as: UTF8.self)
    }

    private static func isASCIIWhitespace(_ b: UInt8) -> Bool {
        b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
    }
}
