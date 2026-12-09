internal import AemiFileSystem
internal import ArgumentParser
internal import EsperluettePublish
internal import Foundation

/// Audits every emitted `.html` file in a directory against Esperluette's a11y, MWG, and security rules.
struct CheckCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "check",
        abstract: "Validate HTML5, accessibility, external link hygiene, and byte budgets."
    )

    @Argument(help: "Built site output directory to audit.")
    var directory: String

    @Option(name: .long, help: "Canonical hostname of the site (used to identify third-party links).")
    var host: String = "localhost"

    @Option(name: .long, help: "Maximum HTML byte budget per page before warning.")
    var maxBytes: Int = 100_000

    func run() throws {
        let walked = try DirectoryWalk.walk(directory)
        let htmlEntries = walked.entries.filter { $0.kind == .file && $0.relativePath.hasSuffix(".html") }
        let knownPaths = Set(htmlEntries.map { Self.routePath(fromRelative: $0.relativePath) })
        var errorCount = 0
        var warningCount = 0

        for entry in htmlEntries {
            let full = URL(fileURLWithPath: directory).appendingPathComponent(entry.relativePath)
            guard let html = try? String(contentsOf: full, encoding: .utf8) else { continue }
            let route = Self.routePath(fromRelative: entry.relativePath)
            let findings = SiteAuditor.auditHTML(
                html,
                path: route,
                siteHost: host,
                knownPaths: knownPaths,
                maxBytes: maxBytes
            )
            for finding in findings {
                let severity = finding.severity == .error ? "error" : "warning"
                if finding.severity == .error { errorCount += 1 } else { warningCount += 1 }
                print("\(entry.relativePath): \(severity): [\(finding.rule)] \(finding.message)")
            }
        }
        print("esperluette check: \(htmlEntries.count) page(s), \(errorCount) error(s), \(warningCount) warning(s)")
        if errorCount > 0 {
            throw ExitCode.failure
        }
    }

    private static func routePath(fromRelative rel: String) -> String {
        if rel == "index.html" { return "/" }
        if rel.hasSuffix("/index.html") { return "/" + rel.dropLast(11) }
        return "/" + rel
    }
}
