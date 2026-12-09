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

/// Configuration for generating strict Cloudflare Pages `_headers` and `_redirects`.
public struct CloudflareHeadersConfig: Sendable, Hashable {
    public let styleHashes: [String]
    public let scriptHashes: [String]
    public let earlyHintStylesheets: [String]
    public let allowMarkdownAlternateLink: Bool

    public init(
        styleHashes: [String] = [],
        scriptHashes: [String] = [],
        earlyHintStylesheets: [String] = [],
        allowMarkdownAlternateLink: Bool = true
    ) {
        self.styleHashes = styleHashes
        self.scriptHashes = scriptHashes
        self.earlyHintStylesheets = earlyHintStylesheets
        self.allowMarkdownAlternateLink = allowMarkdownAlternateLink
    }
}

/// Emits Cloudflare Pages `_headers` (strict CSP with SHA-256 hashes, `103 Early Hints`,
/// immutable cache headers for content-hashed assets) and `_redirects`.
public enum CloudflareArtifacts {
    public static func renderHeaders(_ config: CloudflareHeadersConfig) -> String {
        let styleSrc = (["'self'"] + Array(Set(config.styleHashes)).sorted()).joined(separator: " ")
        let uniqueScripts = Array(Set(config.scriptHashes)).sorted()
        let scriptSrc = uniqueScripts.isEmpty ? "'none'" : uniqueScripts.joined(separator: " ")
        let csp = [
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
            "upgrade-insecure-requests"
        ]
        .joined(separator: "; ")

        var lines: [String] = [
            "/*",
            "  Content-Security-Policy: \(csp)",
            "  X-Frame-Options: DENY",
            "  X-Content-Type-Options: nosniff",
            "  Referrer-Policy: strict-origin-when-cross-origin",
            "  Strict-Transport-Security: max-age=63072000; includeSubDomains; preload",
            "  Permissions-Policy: camera=(), microphone=(), geolocation=(), interest-cohort=()",
            "  Cross-Origin-Opener-Policy: same-origin",
            "  Cross-Origin-Resource-Policy: same-origin",
            "  Cache-Control: public, max-age=0, must-revalidate"
        ]
        for href in config.earlyHintStylesheets {
            lines.append("  Link: <\(href)>; rel=preload; as=style")
        }
        if config.allowMarkdownAlternateLink {
            lines.append("  Link: </llms.txt>; rel=\"describedby\"; type=\"text/plain\"")
        }
        lines.append(contentsOf: [
            "",
            "/assets/*",
            "  X-Robots-Tag: noindex, nofollow, noarchive",
            "  Cache-Control: public, max-age=31536000, immutable"
        ])
        for path in ["/favicon.ico", "/favicon.svg", "/apple-touch-icon.png", "/assets/og/*", "/*.opengraph.jpg"] {
            lines.append(contentsOf: crossOriginRule(for: path))
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func crossOriginRule(for path: String) -> [String] {
        [
            "",
            path,
            "  Access-Control-Allow-Origin: *",
            "  Cross-Origin-Resource-Policy: cross-origin",
            "  Cache-Control: public, max-age=2592000"
        ]
    }

    public static func renderRedirects(_ rules: [RedirectRule]) -> String {
        guard !rules.isEmpty else { return "" }
        return rules.map(\.line).joined(separator: "\n") + "\n"
    }
}
