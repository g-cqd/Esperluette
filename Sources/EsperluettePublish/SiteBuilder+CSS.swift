internal import AemiCSSLinter
internal import Foundation

extension SiteBuilder {
    static func pruneStaleSharedCSS(in outputDirectory: String, keeping currentFilename: String?) {
        let assetsDir = URL(fileURLWithPath: outputDirectory).appendingPathComponent("assets")
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: assetsDir.path) else { return }
        for name in entries where name.hasPrefix("s.") {
            let isCSSOrTwin =
                name.hasSuffix(".css") || name.hasSuffix(".css.gz") || name.hasSuffix(".css.br")
                || name.hasSuffix(".css.zst")
            if isCSSOrTwin && name != currentFilename {
                try? FileManager.default.removeItem(at: assetsDir.appendingPathComponent(name))
            }
        }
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
}
