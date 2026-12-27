public import AemiCSS
internal import AemiDigest
internal import AemiKernel
public import EsperluetteCore

/// Complete rendered output of a single ``Page``.
public struct RenderedPage: Sendable, Hashable {
    public let html: String
    public let markdown: String
    public let externalCSSPath: String?
    public let styleCSPHash: String?
    public let externalLinks: [String]
    public let aemiComponentStyles: [StyleSheet]

    public init(
        html: String,
        markdown: String,
        externalCSSPath: String? = nil,
        styleCSPHash: String? = nil,
        externalLinks: [String] = [],
        aemiComponentStyles: [StyleSheet] = []
    ) {
        self.html = html
        self.markdown = markdown
        self.externalCSSPath = externalCSSPath
        self.styleCSPHash = styleCSPHash
        self.externalLinks = externalLinks
        self.aemiComponentStyles = aemiComponentStyles
    }
}

/// Renders a ``Page`` into a full HTML5 document + Markdown twin, collecting co-located
/// `@Component` / `@Style` sheets and applying pre-optimized `AemiCSS` outputs.
public enum PageRenderer {
    /// Renders a ``Page`` using pre-optimized `AemiCSS` outputs (shared external stylesheet,
    /// per-page inline CSS, and frequency-compacted ``CSSClass`` map).
    public static func render<P: Page>(
        _ page: P,
        scope: RenderScope,
        cssClassMap: [CSSClass: String] = [:],
        externalCSSPath: String? = nil,
        inlineCSS: String? = nil
    ) -> RenderedPage {
        renderWithPreferences(
            page,
            scope: scope,
            cssClassMap: cssClassMap,
            externalCSSPath: externalCSSPath,
            inlineCSS: inlineCSS
        )
        .page
    }

    /// Renders a ``Page`` and also returns the final ``PreferenceValues`` collected during rendering
    /// (used by `SiteBuilder` to auto-collect `Ampersand` ``LiveIR`` bindings from `@Page` routes).
    public static func renderWithPreferences<P: Page>(
        _ page: P,
        scope: RenderScope,
        cssClassMap: [CSSClass: String] = [:],
        externalCSSPath: String? = nil,
        inlineCSS: String? = nil
    ) -> (page: RenderedPage, preferences: PreferenceValues) {
        RenderScope.$current.withValue(scope) {
            var session = RenderSession(cssClassMap: cssClassMap)
            if let pageSheet = (page as? any StyledPage)?.styleSheet ?? page.styleSheet {
                session.appendComponentStyleSheet(pageSheet)
            }
            ViewRenderer.render(page.body, into: &session, scope: scope)

            let effectiveInline = (inlineCSS?.isEmpty ?? true) ? nil : inlineCSS
            let cspHash = effectiveInline.map { cspSHA256(ContentDigest.sha256(Array($0.utf8))) }
            let rendered = assembleDocument(
                metadata: page.metadata,
                route: scope.route,
                bodyHTML: session.html.string,
                bodyMarkdown: session.markdown,
                inlineCSS: effectiveInline,
                externalCSSPath: externalCSSPath,
                cspHash: cspHash,
                headExtras: session.preferences.value(for: HeadPreferenceKey.self),
                externalLinks: session.externalLinks,
                aemiComponentStyles: session.aemiComponentStyles
            )
            return (rendered, session.preferences)
        }
    }

    // swiftlint:disable:next function_parameter_count
    private static func assembleDocument(
        metadata: PageMetadata,
        route: RouteContext,
        bodyHTML: String,
        bodyMarkdown: String,
        inlineCSS: String?,
        externalCSSPath: String?,
        cspHash: String?,
        headExtras: [HeadContribution],
        externalLinks: [String],
        aemiComponentStyles: [StyleSheet] = []
    ) -> RenderedPage {
        let dedupedBody = SVGDeduplicator.deduplicate(bodyHTML)
        var doc = HTMLWriter()
        doc.appendRaw("<!doctype html>")
        doc.element("html", attributes: [("lang", route.locale.code)]) { htmlWriter in
            writeHead(
                metadata: metadata,
                route: route,
                inlineCSS: inlineCSS,
                externalCSSPath: externalCSSPath,
                contributions: headExtras,
                into: &htmlWriter
            )
            htmlWriter.element("body") { body in
                body.appendRaw(dedupedBody)
            }
        }
        let markdown = buildMarkdownTwin(metadata: metadata, body: bodyMarkdown)
        return RenderedPage(
            html: doc.string,
            markdown: markdown,
            externalCSSPath: externalCSSPath,
            styleCSPHash: cspHash,
            externalLinks: externalLinks,
            aemiComponentStyles: aemiComponentStyles
        )
    }

    private static func cspSHA256(_ digest: [UInt8]) -> String {
        "'sha256-\(String(decoding: Base64.encode(digest), as: UTF8.self))'"
    }

    // swiftlint:disable:next function_parameter_count
    private static func writeHead(
        metadata: PageMetadata,
        route: RouteContext,
        inlineCSS: String?,
        externalCSSPath: String?,
        contributions: [HeadContribution],
        into html: inout HTMLWriter
    ) {
        html.element("head") { head in
            let canonicalPath = metadata.canonicalPath.map { RoutePath.format($0, style: route.urlStyle) } ?? route.path
            let canonical = route.absoluteURL(canonicalPath)
            writeMetaTags(metadata, route: route, canonical: canonical, into: &head)
            head.element("link", attributes: [("rel", "canonical"), ("href", canonical)])
            head.element(
                "link",
                attributes: [
                    ("rel", "alternate"), ("type", "text/markdown"),
                    ("href", markdownHref(forRoute: route.path))
                ]
            )
            for (loc, altPath) in route.alternateLocales.sorted(by: { $0.key.code < $1.key.code }) {
                head.element(
                    "link",
                    attributes: [
                        ("rel", "alternate"), ("hreflang", loc.code), ("href", "\(route.siteBaseURL)\(altPath)")
                    ]
                )
            }
            if let defaultPath = route.alternateLocales[route.defaultLocale] {
                head.element(
                    "link",
                    attributes: [
                        ("rel", "alternate"), ("hreflang", "x-default"),
                        ("href", "\(route.siteBaseURL)\(defaultPath)")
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

    private static func writeMetaTags(
        _ metadata: PageMetadata,
        route: RouteContext,
        canonical: String,
        into head: inout HTMLWriter
    ) {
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
            pairs.append(("property", "og:image", route.absoluteURL(ogImage)))
            pairs.append(("property", "og:image:width", "1200"))
            pairs.append(("property", "og:image:height", "630"))
            pairs.append(("name", "twitter:card", "summary_large_image"))
        }
        for (attr, key, value) in pairs {
            head.element("meta", attributes: [(attr, key), ("content", value)])
        }
    }

    private static func writeContributions(_ contributions: [HeadContribution], into head: inout HTMLWriter) {
        var seen: Set<HeadContribution> = []
        for item in contributions where seen.insert(item).inserted {
            switch item {
                case .meta(let name, let content):
                    head.element("meta", attributes: [("name", name), ("content", content)])
                case .link(let rel, let href, let type, let hreflang, let sizes):
                    var attrs: [(String, String?)] = [("rel", rel), ("href", href)]
                    if let type { attrs.append(("type", type)) }
                    if let sizes { attrs.append(("sizes", sizes)) }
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
