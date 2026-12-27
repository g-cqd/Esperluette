/// A single Cloudflare Pages redirect rule (`from to status`).
public struct RedirectRule: Sendable, Hashable {
    public let from: String
    public let to: String
    public let status: Int

    public init(from: String, to: String, status: Int = 301) {
        self.from = from
        self.to = to
        self.status = status
    }

    public var line: String { "\(from) \(to) \(status)" }
}

/// Per-route CSP override emitted when a specific page opts into ``SiteScript`` assets or has a
/// route-specific inline `<style>` SHA-256 hash, keeping the global `/*` policy `script-src 'none'`
/// and constant O(1) header size regardless of site page count.
public struct RouteScriptCSP: Sendable, Hashable {
    public let path: String
    public let allowSelfScripts: Bool
    public let allowWasmUnsafeEval: Bool
    public let scriptHashes: [String]
    public let styleHashes: [String]

    public init(
        path: String,
        allowSelfScripts: Bool = false,
        allowWasmUnsafeEval: Bool = false,
        scriptHashes: [String] = [],
        styleHashes: [String] = []
    ) {
        self.path = path
        self.allowSelfScripts = allowSelfScripts
        self.allowWasmUnsafeEval = allowWasmUnsafeEval
        self.scriptHashes = scriptHashes
        self.styleHashes = styleHashes
    }
}

/// Configuration for generating strict Cloudflare Pages `_headers` and `_redirects`.
public struct CloudflareHeadersConfig: Sendable, Hashable {
    public let styleHashes: [String]
    public let scriptHashes: [String]
    public let allowSelfScripts: Bool
    public let routeScriptCSPs: [RouteScriptCSP]
    public let earlyHintStylesheets: [String]
    public let allowMarkdownAlternateLink: Bool
    public let allowAPICatalogLink: Bool

    public init(
        styleHashes: [String] = [],
        scriptHashes: [String] = [],
        allowSelfScripts: Bool = false,
        routeScriptCSPs: [RouteScriptCSP] = [],
        earlyHintStylesheets: [String] = [],
        allowMarkdownAlternateLink: Bool = true,
        allowAPICatalogLink: Bool = true
    ) {
        self.styleHashes = styleHashes
        self.scriptHashes = scriptHashes
        self.allowSelfScripts = allowSelfScripts
        self.routeScriptCSPs = routeScriptCSPs
        self.earlyHintStylesheets = earlyHintStylesheets
        self.allowMarkdownAlternateLink = allowMarkdownAlternateLink
        self.allowAPICatalogLink = allowAPICatalogLink
    }
}

/// Emits Cloudflare Pages `_headers` (strict CSP with SHA-256 hashes, `103 Early Hints`,
/// immutable cache headers for content-hashed assets, CORS & MIME types for `.well-known` discovery)
/// and `_redirects`.
public enum CloudflareArtifacts {
    public static func cspHeaderValue(
        styleHashes: [String],
        scriptHashes: [String],
        allowSelfScripts: Bool,
        allowWasmUnsafeEval: Bool = false
    ) -> String {
        let styleSrc = (["'self'"] + Array(Set(styleHashes)).sorted()).joined(separator: " ")
        let uniqueScripts = Array(Set(scriptHashes)).sorted()
        let scriptParts =
            (allowSelfScripts ? ["'self'"] : [])
            + (allowWasmUnsafeEval ? ["'wasm-unsafe-eval'"] : [])
            + uniqueScripts
        let scriptSrc = scriptParts.isEmpty ? "'none'" : scriptParts.joined(separator: " ")
        return [
            "default-src 'none'",
            "base-uri 'self'",
            "form-action 'self'",
            "frame-ancestors 'none'",
            "img-src 'self' data:",
            "media-src 'self'",
            "font-src 'self'",
            "style-src \(styleSrc)",
            "script-src \(scriptSrc)",
            "connect-src 'self'",
            "require-trusted-types-for 'script'",
            "upgrade-insecure-requests"
        ]
        .joined(separator: "; ")
    }

    /// Computes route-keyed CSP header overrides for every entry in `config.routeScriptCSPs`,
    /// merging multiple entries for the same route path cleanly.
    public static func routeCSPValues(_ config: CloudflareHeadersConfig) -> [String: String] {
        struct Merged {
            var allowSelf = false
            var allowWasm = false
            var scriptHashes: [String] = []
            var styleHashes: [String] = []
        }
        var grouped: [String: Merged] = [:]
        for route in config.routeScriptCSPs {
            var entry = grouped[route.path] ?? Merged()
            entry.allowSelf = entry.allowSelf || route.allowSelfScripts
            entry.allowWasm = entry.allowWasm || route.allowWasmUnsafeEval
            entry.scriptHashes.append(contentsOf: route.scriptHashes)
            entry.styleHashes.append(contentsOf: route.styleHashes)
            grouped[route.path] = entry
        }
        var map: [String: String] = [:]
        for (path, entry) in grouped {
            let mergedStyles = config.styleHashes + entry.styleHashes
            let mergedScripts = config.scriptHashes + entry.scriptHashes
            let mergedSelf = config.allowSelfScripts || entry.allowSelf
            map[path] = cspHeaderValue(
                styleHashes: mergedStyles,
                scriptHashes: mergedScripts,
                allowSelfScripts: mergedSelf,
                allowWasmUnsafeEval: entry.allowWasm
            )
        }
        return map
    }

    public static func baseHeaderPairs(_ config: CloudflareHeadersConfig) -> [(String, String)] {
        let csp = cspHeaderValue(
            styleHashes: config.styleHashes,
            scriptHashes: config.scriptHashes,
            allowSelfScripts: config.allowSelfScripts
        )

        return [
            ("Content-Security-Policy", csp),
            ("X-Frame-Options", "DENY"),
            ("X-Content-Type-Options", "nosniff"),
            ("Referrer-Policy", "strict-origin-when-cross-origin"),
            ("Strict-Transport-Security", "max-age=63072000; includeSubDomains; preload"),
            ("Permissions-Policy", "camera=(), microphone=(), geolocation=()"),
            ("Cross-Origin-Opener-Policy", "same-origin"),
            ("Cross-Origin-Resource-Policy", "same-origin"),
            ("Cache-Control", "public, max-age=0, must-revalidate")
        ]
    }

    public static func linkHeaderValues(_ config: CloudflareHeadersConfig) -> [String] {
        var links = config.earlyHintStylesheets.map { "<\($0)>; rel=preload; as=style" }
        if config.allowMarkdownAlternateLink {
            links.append("</llms.txt>; rel=\"describedby\"; type=\"text/plain\"")
        }
        if config.allowAPICatalogLink {
            links.append("</.well-known/api-catalog>; rel=\"api-catalog\"")
        }
        return links
    }

    public static func renderHeaders(_ config: CloudflareHeadersConfig) -> String {
        var lines: [String] = ["/*"]
        for (name, value) in baseHeaderPairs(config) {
            lines.append("  \(name): \(value)")
        }
        for link in linkHeaderValues(config) {
            lines.append("  Link: \(link)")
        }
        let routeCSPs = routeCSPValues(config)
        for path in routeCSPs.keys.sorted() {
            if let routeCSP = routeCSPs[path] {
                lines.append(contentsOf: [
                    "",
                    path,
                    "  ! Content-Security-Policy",
                    "  Content-Security-Policy: \(routeCSP)"
                ])
            }
        }
        lines.append(contentsOf: [
            "",
            "/assets/*",
            "  X-Robots-Tag: noindex, nofollow, noarchive",
            "  ! Cache-Control",
            "  Cache-Control: public, max-age=31536000, immutable",
            "",
            "/*.jxl",
            "  Content-Type: image/jxl",
            "",
            "/*.wasm",
            "  Content-Type: application/wasm"
        ])
        let publicMediaPaths = [
            "/favicon.ico", "/favicon.svg", "/apple-touch-icon.png", "/assets/og/*", "/*.opengraph.jpg"
        ]
        let publicFeedPaths = [
            "/feed.xml", "/rss.xml", "/atom.xml", "/llms.txt", "/llms-full.txt", "/robots.txt", "/sitemap.xml",
            "/sitemap-*.xml"
        ]
        for path in publicMediaPaths + publicFeedPaths {
            lines.append(contentsOf: publicResourceRule(path: path, contentType: nil, maxAge: 86_400))
        }
        if config.allowAPICatalogLink {
            let jsonType = "application/json; charset=utf-8"
            lines.append(
                contentsOf: publicResourceRule(
                    path: "/.well-known/api-catalog",
                    contentType: "application/linkset+json",
                    maxAge: 3600
                )
            )
            for jsonPath in [
                "/.well-known/ai-catalog.json",
                "/.well-known/mcp/server-card.json",
                "/.well-known/agent-skills/index.json"
            ] {
                lines.append(contentsOf: publicResourceRule(path: jsonPath, contentType: jsonType, maxAge: 3600))
            }
            lines.append(
                contentsOf: publicResourceRule(
                    path: "/.well-known/agent-skills/*/SKILL.md",
                    contentType: "text/markdown; charset=utf-8",
                    maxAge: 3600
                )
            )
            lines.append(contentsOf: publicResourceRule(path: "/api/*", contentType: nil, maxAge: 3600))
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func publicResourceRule(path: String, contentType: String?, maxAge: Int) -> [String] {
        var out = ["", path]
        if let contentType { out.append("  Content-Type: \(contentType)") }
        out.append(contentsOf: [
            "  Access-Control-Allow-Origin: *",
            "  Cross-Origin-Resource-Policy: cross-origin",
            "  ! Cache-Control",
            "  Cache-Control: public, max-age=\(maxAge), must-revalidate"
        ])
        return out
    }

    public static func renderRedirects(_ rules: [RedirectRule]) -> String {
        guard !rules.isEmpty else { return "" }
        return rules.map(\.line).joined(separator: "\n") + "\n"
    }
}
