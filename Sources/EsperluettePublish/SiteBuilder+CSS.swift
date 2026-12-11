internal import AemiCSSLinter
internal import AemiIO
internal import EsperluetteAssets
internal import EsperluetteCore
internal import Foundation

extension SiteBuilder {
    static func pruneStaleHashedAsset(
        in outputDirectory: String,
        prefix: String,
        extension ext: String,
        keeping currentFilename: String?
    ) {
        let assetsDir = URL(fileURLWithPath: outputDirectory).appendingPathComponent("assets")
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: assetsDir.path) else { return }
        for name in entries where name.hasPrefix(prefix) {
            let isMatch =
                name.hasSuffix(".\(ext)") || name.hasSuffix(".\(ext).gz") || name.hasSuffix(".\(ext).br")
                || name.hasSuffix(".\(ext).zst")
            if isMatch && name != currentFilename {
                try? FileManager.default.removeItem(at: assetsDir.appendingPathComponent(name))
            }
        }
    }

    static func pruneStaleSharedCSS(in outputDirectory: String, keeping currentFilename: String?) {
        pruneStaleHashedAsset(in: outputDirectory, prefix: "s.", extension: "css", keeping: currentFilename)
    }

    static func validateEmittedCSS(_ css: String, path: String, into findings: inout [AuditFinding]) {
        for diag in W3CCSSValidator.validate(css) {
            findings.append(
                AuditFinding(
                    severity: diag.severity == .error ? .error : .warning,
                    path: path,
                    rule: diag.ruleID,
                    message: diag.message
                )
            )
        }
    }

    static func filePath(forRoute route: String, ext: String) -> String {
        let trimmed = route.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty { return "index.\(ext)" }
        if trimmed.hasSuffix(".\(ext)") { return trimmed }
        return "\(trimmed)/index.\(ext)"
    }

    static func emittedHTMLPath(for entry: SitePageEntry) -> String {
        switch entry.pageKind {
            case .page:
                filePath(forRoute: entry.route.path, ext: "html")
            case .error(let status):
                filePath(forErrorStatus: status, route: entry.route)
        }
    }

    static func filePath(forErrorStatus status: ErrorPageStatus, route: RouteContext) -> String {
        if route.locale == route.defaultLocale && route.localePrefixStrategy == .omitDefault {
            return status.outputFileName
        }
        return "\(route.locale.languageCode)/\(status.outputFileName)"
    }

    /// Rewrites root-relative `href="/..."`, `src="/..."`, and CSS `url("/...")` references under
    /// `prefix` for subpath hosts (such as GitHub Pages project sites `https://<owner>.github.io/<repo>`).
    static func applyMountPrefix(_ html: String, prefix: String) -> String {
        guard !prefix.isEmpty else { return html }
        let cleanPrefix = RoutePath.normalize(prefix)
        guard cleanPrefix != "/" else { return html }
        let escapedPrefix = "\(cleanPrefix)/"
        var result = html
        for attr in ["href=\"/", "src=\"/", "url(\"/"] {
            var rebuilt = ""
            rebuilt.reserveCapacity(result.utf8.count + 256)
            var cursor = result.startIndex
            while let match = result.range(of: attr, range: cursor ..< result.endIndex) {
                rebuilt.append(contentsOf: result[cursor ..< match.lowerBound])
                let afterSlash = match.upperBound
                let isProtocolRelative = afterSlash < result.endIndex && result[afterSlash] == "/"
                let rest = result[afterSlash...]
                let alreadyMounted =
                    rest.hasPrefix(String(escapedPrefix.dropFirst()))
                    || rest.hasPrefix("\(String(cleanPrefix.dropFirst()))\"")
                if isProtocolRelative || alreadyMounted {
                    rebuilt.append(contentsOf: result[match])
                } else {
                    let attrName = attr.dropLast()  // `href="` or `src="`
                    rebuilt.append(contentsOf: attrName)
                    rebuilt.append(contentsOf: cleanPrefix)
                    rebuilt.append("/")
                }
                cursor = afterSlash
            }
            rebuilt.append(contentsOf: result[cursor...])
            result = rebuilt
        }
        return result
    }

    static func markdownPath(forRoute route: String) -> String {
        let trimmed = route.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? "index.md" : "\(trimmed).md"
    }

    static func injectBeforeBodyClose(_ snippet: String, into html: String) -> String {
        guard let range = html.range(of: "</body>", options: .backwards) else { return html + snippet }
        var copy = html
        copy.insert(contentsOf: snippet, at: range.lowerBound)
        return copy
    }

    static func writeAsset(
        _ bytes: [UInt8],
        relative: String,
        root: String,
        compress: Bool,
        emitted: inout [String]
    ) throws {
        try writeRaw(bytes, relative: relative, root: root, emitted: &emitted)
        guard compress else { return }
        let variants = Precompressor.compress(bytes)
        if let gz = variants.gzip { try writeRaw(gz, relative: "\(relative).gz", root: root, emitted: &emitted) }
        if let zst = variants.zstd { try writeRaw(zst, relative: "\(relative).zst", root: root, emitted: &emitted) }
        if let br = variants.brotli { try writeRaw(br, relative: "\(relative).br", root: root, emitted: &emitted) }
    }

    static func writeTextFiles(_ files: [String: String], root: String, emitted: inout [String]) throws {
        for (relPath, content) in files.sorted(by: { $0.key < $1.key }) {
            try writeRaw(Array(content.utf8), relative: relPath, root: root, emitted: &emitted)
        }
    }

    static func writeRaw(_ bytes: [UInt8], relative: String, root: String, emitted: inout [String]) throws {
        let fullURL = URL(fileURLWithPath: root).appendingPathComponent(relative)
        try FileManager.default.createDirectory(
            at: fullURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try AtomicFile.replace(at: fullURL.path, with: bytes)
        emitted.append(relative)
    }
}
