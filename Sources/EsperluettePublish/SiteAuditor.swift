internal import AemiColor
public import AemiHTML
internal import Dispatch
internal import EsperluetteCore
internal import EsperluetteHTML
internal import Foundation
internal import Synchronization

/// A conformance issue reported by ``SiteAuditor`` (`esperluette check`).
public struct AuditFinding: Sendable, Hashable {
    public enum Severity: Sendable, Hashable {
        case error
        case warning
    }

    public let severity: Severity
    public let path: String
    public let rule: String
    public let message: String

    public init(severity: Severity, path: String, rule: String, message: String) {
        self.severity = severity
        self.path = path
        self.rule = rule
        self.message = message
    }
}

/// Pair of foreground and background hex colors verified against WCAG 2.1 AA + APCA thresholds.
public struct ContrastPair: Sendable, Hashable {
    public let name: String
    public let foregroundHex: String
    public let backgroundHex: String
    public let minimumWCAGRatio: Double

    public init(name: String, foregroundHex: String, backgroundHex: String, minimumWCAGRatio: Double = 4.5) {
        self.name = name
        self.foregroundHex = foregroundHex
        self.backgroundHex = backgroundHex
        self.minimumWCAGRatio = minimumWCAGRatio
    }
}

/// Conformance gate powered by `AemiHTML.HTMLParser` and `AemiColor.Contrast`.
///
/// Validates Google Modern Web Guidance, accessibility, link hygiene, and byte budgets on emitted HTML.
public enum SiteAuditor {
    public static func auditHTML(
        _ html: String,
        path: String,
        siteHost: String,
        knownPaths: Set<String> = [],
        maxBytes: Int = 100_000
    ) -> [AuditFinding] {
        let bytes = Array(html.utf8)
        let doc = HTMLParser.parse(bytes)
        return auditDocument(
            doc,
            byteCount: bytes.count,
            path: path,
            siteHost: siteHost,
            knownPaths: knownPaths,
            maxBytes: maxBytes
        )
    }

    /// Audits an already-parsed ``HTMLDocument`` (avoiding duplicate HTML5 parsing when paired with
    /// ``WHATWGValidator``).
    public static func auditDocument(
        _ doc: HTMLDocument,
        byteCount: Int,
        path: String,
        siteHost: String,
        knownPaths: Set<String> = [],
        maxBytes: Int = 100_000
    ) -> [AuditFinding] {
        var findings: [AuditFinding] = []
        if byteCount > maxBytes {
            findings.append(
                AuditFinding(
                    severity: .warning,
                    path: path,
                    rule: "budget.htmlBytes",
                    message: "HTML size \(byteCount) B exceeds budget \(maxBytes) B"
                )
            )
        }

        let nodes = doc.preorder().nodes
        auditDocumentRoot(doc, nodes: nodes, path: path, findings: &findings)
        auditHeadings(doc, nodes: nodes, path: path, findings: &findings)
        auditImages(doc, nodes: nodes, path: path, findings: &findings)
        auditLinks(doc, nodes: nodes, path: path, siteHost: siteHost, knownPaths: knownPaths, findings: &findings)
        auditAccessibility(doc, nodes: nodes, path: path, findings: &findings)
        return findings
    }

    /// Checks theme color pairs against WCAG 2.1 contrast ratios using `AemiColor`.
    public static func auditContrast(_ pairs: [ContrastPair]) -> [AuditFinding] {
        var findings: [AuditFinding] = []
        for pair in pairs {
            guard let fg = RGB(hex: pair.foregroundHex), let bg = RGB(hex: pair.backgroundHex) else {
                findings.append(
                    AuditFinding(
                        severity: .error,
                        path: "theme",
                        rule: "contrast.invalidHex",
                        message: "Invalid hex color in pair '\(pair.name)'"
                    )
                )
                continue
            }
            let ratio = Contrast.ratio(fg, bg)
            if ratio < pair.minimumWCAGRatio {
                findings.append(
                    AuditFinding(
                        severity: .error,
                        path: "theme",
                        rule: "contrast.wcag",
                        message: "'\(pair.name)' contrast \(ratio) is below minimum \(pair.minimumWCAGRatio)"
                    )
                )
            }
        }
        return findings
    }

    static func attrString(_ name: String, of node: HTMLDocument.Node, in doc: HTMLDocument) -> String? {
        guard let slice = doc.attribute(name, of: node) else { return nil }
        return String(decoding: slice, as: UTF8.self)
    }

    static func recordError(
        _ rule: String,
        _ message: String,
        path: String,
        into findings: inout [AuditFinding]
    ) {
        findings.append(AuditFinding(severity: .error, path: path, rule: rule, message: message))
    }

    private static func auditDocumentRoot(
        _ doc: HTMLDocument,
        nodes: [HTMLDocument.Node],
        path: String,
        findings: inout [AuditFinding]
    ) {
        guard let htmlNode = nodes.first(where: { doc.isElement($0, "html") }) else { return }
        if (attrString("lang", of: htmlNode, in: doc) ?? "").isEmpty {
            recordError("a11y.lang", "<html> missing lang", path: path, into: &findings)
        }
    }

    private static func auditHeadings(
        _ doc: HTMLDocument,
        nodes: [HTMLDocument.Node],
        path: String,
        findings: inout [AuditFinding]
    ) {
        var h1Count = 0
        var lastLevel = 0
        for node in nodes {
            guard let level = headingLevel(doc, node) else { continue }
            if level == 1 { h1Count += 1 }
            if lastLevel > 0 && level > lastLevel + 1 {
                findings.append(
                    AuditFinding(
                        severity: .warning,
                        path: path,
                        rule: "a11y.headingOrder",
                        message: "Heading jumps from h\(lastLevel) to h\(level)"
                    )
                )
            }
            lastLevel = level
        }
        if h1Count != 1 {
            findings.append(
                AuditFinding(
                    severity: .error,
                    path: path,
                    rule: "a11y.h1Count",
                    message: "Expected exactly 1 <h1>, found \(h1Count)"
                )
            )
        }
    }

    private static func headingLevel(_ doc: HTMLDocument, _ node: HTMLDocument.Node) -> Int? {
        for lvl in 1 ... 6 where doc.isElement(node, "h\(lvl)") { return lvl }
        return nil
    }

    private static func auditImages(
        _ doc: HTMLDocument,
        nodes: [HTMLDocument.Node],
        path: String,
        findings: inout [AuditFinding]
    ) {
        for node in nodes where doc.isElement(node, "img") {
            if doc.attribute("alt", of: node) == nil {
                recordError("a11y.imgAlt", "<img> missing alt", path: path, into: &findings)
            }
            if doc.attribute("width", of: node) == nil || doc.attribute("height", of: node) == nil {
                recordError("mwg.imgDimensions", "<img> missing width/height (CLS risk)", path: path, into: &findings)
            }
        }
    }

    private static func auditLinks(
        _ doc: HTMLDocument,
        nodes: [HTMLDocument.Node],
        path: String,
        siteHost: String,
        knownPaths: Set<String>,
        findings: inout [AuditFinding]
    ) {
        for node in nodes where doc.isElement(node, "a") {
            guard let href = attrString("href", of: node, in: doc), !href.isEmpty else { continue }
            if ExternalLinkPolicy.isExternal(href: href, siteHost: siteHost) {
                let target = attrString("target", of: node, in: doc)
                let rel = attrString("rel", of: node, in: doc) ?? ""
                if target != "_blank" || !rel.contains("noopener") {
                    findings.append(
                        AuditFinding(
                            severity: .error,
                            path: path,
                            rule: "security.externalLink",
                            message: "External link '\(href)' missing target=_blank / rel=noopener"
                        )
                    )
                }
            } else if !knownPaths.isEmpty, href.hasPrefix("/"), !href.hasPrefix("//") {
                let noFrag = href.split(separator: "#", maxSplits: 1).first.map(String.init) ?? href
                let clean = noFrag.split(separator: "?", maxSplits: 1).first.map(String.init) ?? noFrag
                if !clean.isEmpty && !knownPaths.contains(clean) {
                    findings.append(
                        AuditFinding(
                            severity: .error,
                            path: path,
                            rule: "links.brokenInternal",
                            message: "Broken internal link '\(clean)'"
                        )
                    )
                }
            }
        }
    }

    /// Verifies that every local `<img src="/...">` and `<source src/srcset="/...">` referenced by
    /// emitted HTML files exists on disk inside `outputDirectory`.
    public static func auditEmittedAssets(inOutputDirectory outputDirectory: String) -> [AuditFinding] {
        let fm = FileManager.default
        let rootURL = URL(fileURLWithPath: outputDirectory)
        guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return []
        }
        var findings: [AuditFinding] = []
        while let url = enumerator.nextObject() as? URL {
            guard url.pathExtension == "html", let data = try? Data(contentsOf: url) else { continue }
            let relPath = "/" + url.path.replacingOccurrences(of: rootURL.path + "/", with: "")
            let doc = HTMLParser.parse(Array(data))
            for node in doc.preorder().nodes {
                var refs: [String] = []
                if doc.isElement(node, "img") || doc.isElement(node, "source") || doc.isElement(node, "video") {
                    if let src = attrString("src", of: node, in: doc) { refs.append(src) }
                    if let srcset = attrString("srcset", of: node, in: doc) {
                        for part in srcset.split(separator: ",") {
                            if let first = part.split(whereSeparator: \.isWhitespace).first {
                                refs.append(String(first))
                            }
                        }
                    }
                }
                for ref in refs where ref.hasPrefix("/") && !ref.hasPrefix("//") {
                    let clean =
                        ref.split(separator: "?", maxSplits: 1).first.map(String.init) ?? ref
                    let diskPath = rootURL.appendingPathComponent(String(clean.dropFirst())).path
                    if !fm.fileExists(atPath: diskPath) {
                        recordError(
                            "assets.missing",
                            "Missing local media asset '\(clean)'",
                            path: relPath,
                            into: &findings
                        )
                    }
                }
            }
        }
        return findings
    }
}

/// Summary returned by ``SiteAuditor/auditDirectory(_:siteHost:maxBytes:)``.
public struct DirectoryAuditReport: Sendable, Hashable {
    public let pageCount: Int
    public let findings: [AuditFinding]

    public init(pageCount: Int, findings: [AuditFinding]) {
        self.pageCount = pageCount
        self.findings = findings
    }
}

extension SiteAuditor {
    /// Audits every `.html` file and local media reference inside an emitted output directory
    /// using `WHATWGValidator`, `SiteAuditor.auditHTML`, and `SiteAuditor.auditEmittedAssets`.
    public static func auditDirectory(
        _ outputDirectory: String,
        siteHost: String = "localhost",
        maxBytes: Int = 100_000
    ) throws -> DirectoryAuditReport {
        let fm = FileManager.default
        let rootURL = URL(fileURLWithPath: outputDirectory).standardizedFileURL
        guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return DirectoryAuditReport(pageCount: 0, findings: [])
        }
        var htmlFiles: [(route: String, url: URL)] = []
        var knownPaths: Set<String> = []
        while let url = enumerator.nextObject() as? URL {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let rel = url.standardizedFileURL.path.replacingOccurrences(of: rootURL.path + "/", with: "")
            knownPaths.insert("/" + rel)
            if rel.hasSuffix(".html") {
                let route = routePath(fromRelative: rel)
                knownPaths.insert(route)
                knownPaths.insert(RoutePath.format(route, style: .trailingSlash))
                htmlFiles.append((route, url))
            }
        }
        htmlFiles.sort { $0.route < $1.route }

        let filesSnapshot = htmlFiles
        let perPage = Mutex<[[AuditFinding]]>(Array(repeating: [], count: filesSnapshot.count))
        let knownSnapshot = knownPaths
        DispatchQueue.concurrentPerform(iterations: filesSnapshot.count) { idx in
            let item = filesSnapshot[idx]
            guard let html = try? String(contentsOf: item.url, encoding: .utf8) else { return }
            let doc = HTMLParser.parse(Array(html.utf8))
            var local = WHATWGValidator.validate(document: doc, route: item.route)
            local.append(
                contentsOf: auditHTML(
                    html,
                    path: item.route,
                    siteHost: siteHost,
                    knownPaths: knownSnapshot,
                    maxBytes: maxBytes
                )
            )
            perPage.withLock { $0[idx] = local }
        }
        var findings = perPage.withLock { $0 }.flatMap(\.self)
        findings.append(contentsOf: auditEmittedAssets(inOutputDirectory: outputDirectory))
        return DirectoryAuditReport(pageCount: htmlFiles.count, findings: findings)
    }

    private static func routePath(fromRelative rel: String) -> String {
        if rel == "index.html" { return "/" }
        if rel.hasSuffix("/index.html") { return "/" + rel.dropLast(11) }
        return "/" + rel
    }
}
