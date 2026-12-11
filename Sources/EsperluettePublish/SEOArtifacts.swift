internal import AemiDigest
internal import AemiKernel
public import EsperluetteCore

/// A single entry in a sectioned sitemap (page, archive item, or machine-readable export).
public struct SitemapEntry: Sendable, Hashable {
    public let section: String
    public let path: String
    public let lastModified: String?
    public let alternates: [LocaleIdentifier: String]
    public let defaultAlternatePath: String?

    public init(
        section: String = "pages",
        path: String,
        lastModified: String? = nil,
        alternates: [LocaleIdentifier: String] = [:],
        defaultAlternatePath: String? = nil
    ) {
        self.section = section
        self.path = path
        self.lastModified = lastModified
        self.alternates = alternates
        self.defaultAlternatePath = defaultAlternatePath
    }
}

/// Cloudflare Content Signals policy declared in `robots.txt`.
public struct ContentSignals: Sendable, Hashable {
    public let search: Bool
    public let aiInput: Bool
    public let aiTrain: Bool

    public init(search: Bool = true, aiInput: Bool = true, aiTrain: Bool = false) {
        self.search = search
        self.aiInput = aiInput
        self.aiTrain = aiTrain
    }

    public var directive: String {
        "Content-Signal: search=\(search ? "yes" : "no"), ai-input=\(aiInput ? "yes" : "no"), ai-train=\(aiTrain ? "yes" : "no")"
    }
}

/// Summary of a rendered page used to emit `llms.txt` and `llms-full.txt`.
public struct LLMsPageSummary: Sendable, Hashable {
    public let title: String
    public let description: String
    public let path: String
    public let markdownPath: String
    public let markdownBody: String

    public init(title: String, description: String, path: String, markdownPath: String, markdownBody: String) {
        self.title = title
        self.description = description
        self.path = path
        self.markdownPath = markdownPath
        self.markdownBody = markdownBody
    }
}

/// A curated extra section emitted after `## Pages` in `llms.txt` (for example live services or open-source projects).
public struct LLMsSection: Sendable, Hashable {
    public struct Link: Sendable, Hashable {
        public let title: String
        public let url: String
        public let summary: String

        public init(_ title: String, url: String, summary: String = "") {
            self.title = title
            self.url = url
            self.summary = summary
        }
    }

    public let heading: String
    public let links: [Link]

    public init(heading: String, links: [Link]) {
        self.heading = heading
        self.links = links
    }
}

/// Generates sectioned sitemaps (with `hreflang` & `x-default`), `robots.txt` Content Signals,
/// `llms.txt` / `llms-full.txt`, and MWG Speculation Rules JSON + its CSP SHA-256 hash.
public enum SEOArtifacts {
    /// Produces `/sitemap.xml` (index) and one `/sitemap-<section>.xml` per section.
    public static func renderSitemaps(
        entries: [SitemapEntry],
        siteBaseURL: String
    ) -> [String: String] {
        var bySection: [String: [SitemapEntry]] = [:]
        for entry in entries {
            bySection[entry.section, default: []].append(entry)
        }
        var files: [String: String] = [:]
        let sections = bySection.keys.sorted()

        for section in sections {
            let items = (bySection[section] ?? []).sorted { $0.path < $1.path }
            var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            xml += "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\""
            xml += " xmlns:xhtml=\"http://www.w3.org/1999/xhtml\">\n"
            for item in items {
                xml += "  <url>\n"
                xml += "    <loc>\(escapeXML("\(siteBaseURL)\(item.path)"))</loc>\n"
                if let lastMod = item.lastModified {
                    xml += "    <lastmod>\(escapeXML(lastMod))</lastmod>\n"
                }
                for (locale, altPath) in item.alternates.sorted(by: { $0.key.code < $1.key.code }) {
                    xml += "    <xhtml:link rel=\"alternate\" hreflang=\"\(escapeXML(locale.code))\" "
                    xml += "href=\"\(escapeXML("\(siteBaseURL)\(altPath)"))\"/>\n"
                }
                if let def = item.defaultAlternatePath {
                    xml += "    <xhtml:link rel=\"alternate\" hreflang=\"x-default\" "
                    xml += "href=\"\(escapeXML("\(siteBaseURL)\(def)"))\"/>\n"
                }
                xml += "  </url>\n"
            }
            xml += "</urlset>\n"
            files["sitemap-\(section).xml"] = xml
        }

        var index = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        index += "<sitemapindex xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n"
        for section in sections {
            index += "  <sitemap><loc>\(escapeXML("\(siteBaseURL)/sitemap-\(section).xml"))</loc></sitemap>\n"
        }
        index += "</sitemapindex>\n"
        files["sitemap.xml"] = index
        return files
    }

    public static func renderRobotsTxt(
        siteBaseURL: String,
        signals: ContentSignals = ContentSignals(),
        aiCatalogURL: String? = nil
    ) -> String {
        var lines = [
            "User-agent: *",
            signals.directive,
            "Allow: /",
            "",
            "Sitemap: \(siteBaseURL)/sitemap.xml"
        ]
        if let aiCatalogURL {
            lines.append("Agentmap: \(aiCatalogURL)")
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    public static func renderLLMsTxt(
        siteTitle: String,
        siteSummary: String,
        siteBaseURL: String,
        pages: [LLMsPageSummary],
        extraSections: [LLMsSection] = []
    ) -> (index: String, full: String) {
        var indexLines = [
            "# \(siteTitle)",
            "",
            "> \(siteSummary)",
            "",
            "## Pages",
            ""
        ]
        var fullParts = ["# \(siteTitle)", "", "> \(siteSummary)", ""]
        for page in pages.sorted(by: { $0.path < $1.path }) {
            indexLines.append("- [\(page.title)](\(siteBaseURL)\(page.markdownPath)): \(page.description)")
            fullParts.append("---\n\nURL: \(siteBaseURL)\(page.path)\n\n\(page.markdownBody)")
        }
        for section in extraSections where !section.links.isEmpty {
            indexLines.append("")
            indexLines.append("## \(section.heading)")
            indexLines.append("")
            for link in section.links {
                let tail = link.summary.isEmpty ? "" : ": \(link.summary)"
                indexLines.append("- [\(link.title)](\(link.url))\(tail)")
            }
        }
        indexLines.append("")
        return (indexLines.joined(separator: "\n"), fullParts.joined(separator: "\n"))
    }

    /// Google MWG Speculation Rules (`prefetch` on hover, `prerender` on pointer-down for internal
    /// links, excluding downloads/external links) plus its SHA-256 CSP hash.
    public static func speculationRules(mountPrefix: String = "") -> (scriptTag: String, cspHash: String) {
        let pattern = mountPrefix.isEmpty ? "/*" : "\(RoutePath.normalize(mountPrefix))/*"
        let json =
            #"{"prefetch":[{"where":{"and":[{"href_matches":""# + pattern
            + #""},{"not":{"selector_matches":"[download],[target=_blank]"}}]},"eagerness":"moderate"}],"prerender":[{"where":{"and":[{"href_matches":""#
            + pattern
            + #""},{"not":{"selector_matches":"[download],[target=_blank]"}}]},"eagerness":"conservative"}]}"#
        return hashedScript(openTag: "<script type=\"speculationrules\">", body: json)
    }

    /// Tiny progressive-enhancement reveal script for `<picture data-lqip>` images plus its SHA-256
    /// CSP hash. Already-cached images stay immediately visible (`opacity: 1`); still-loading images
    /// hold `data-lqip-pending` until decoded so CSS can cross-dissolve smoothly over the placeholder.
    public static func lqipRevealScript() -> (scriptTag: String, cspHash: String) {
        let js =
            #"for(const i of document.querySelectorAll('picture[data-lqip] img')){if(!i.complete){i.dataset.lqipPending='';const r=()=>{delete i.dataset.lqipPending},d=()=>i.decode?i.decode().then(r,r):r();i.addEventListener('load',d,{once:true});if(i.complete)d()}}"#
        return hashedScript(openTag: "<script>", body: js)
    }

    private static func hashedScript(openTag: String, body: String) -> (scriptTag: String, cspHash: String) {
        let digest = ContentDigest.sha256(Array(body.utf8))
        let b64 = String(decoding: Base64.encode(digest), as: UTF8.self)
        return ("\(openTag)\(body)</script>", "'sha256-\(b64)'")
    }

    static func escapeXML(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.utf8.count)
        for ch in value {
            switch ch {
                case "&": out.append("&amp;")
                case "<": out.append("&lt;")
                case ">": out.append("&gt;")
                case "\"": out.append("&quot;")
                case "'": out.append("&apos;")
                default: out.append(ch)
            }
        }
        return out
    }
}
