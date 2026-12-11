internal import AemiJSON
internal import ArgumentParser
internal import EsperluettePublish
internal import Foundation

struct AuditOptions: ParsableArguments {
    @Option(name: .long, help: "Canonical hostname of the site (used to identify third-party links).")
    var host: String = "localhost"

    @Option(name: .long, help: "Maximum HTML byte budget per page before warning.")
    var maxBytes: Int = 100_000

    @Flag(name: .long, help: "Emit findings as JSON for CI pipelines.")
    var json: Bool = false

    func execute(directory: String, label: String) throws {
        let result = try SiteAuditor.auditDirectory(directory, siteHost: host, maxBytes: maxBytes)
        let errors = result.findings.filter { $0.severity == .error }.count
        let warnings = result.findings.count - errors
        if json {
            let payload = JSONReport(
                pageCount: result.pageCount,
                errorCount: errors,
                warningCount: warnings,
                findings: result.findings
            )
            var encoder = AemiJSON.JSONEncoder()
            encoder.options.prettyPrinted = true
            encoder.options.keyOrder = .sorted
            print(String(decoding: try encoder.encodeToBytes(payload), as: UTF8.self))
        } else {
            for finding in result.findings {
                let sev = finding.severity == .error ? "error" : "warning"
                print("[\(sev)] \(finding.path) (\(finding.rule)): \(finding.message)")
            }
            print("esperluette \(label): \(result.pageCount) page(s), \(errors) error(s), \(warnings) warning(s)")
        }
        if errors > 0 { throw ExitCode.failure }
    }

    private struct JSONReport: Encodable {
        let pageCount: Int
        let errorCount: Int
        let warningCount: Int
        let findings: [Item]

        struct Item: Encodable {
            let severity: String
            let path: String
            let rule: String
            let message: String
        }

        init(pageCount: Int, errorCount: Int, warningCount: Int, findings: [AuditFinding]) {
            self.pageCount = pageCount
            self.errorCount = errorCount
            self.warningCount = warningCount
            self.findings = findings.map {
                Item(
                    severity: $0.severity == .error ? "error" : "warning",
                    path: $0.path,
                    rule: $0.rule,
                    message: $0.message
                )
            }
        }
    }
}

/// Audits a built static site directory against Esperluette's HTML5, accessibility, security,
/// external-link, and emitted-asset quality rules.
struct AuditCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "audit",
        abstract: "Run full HTML5, accessibility, link hygiene, and asset audits on a built directory."
    )

    @Argument(help: "Built site directory to audit (default: dist).")
    var directory: String = "dist"

    @OptionGroup var audit: AuditOptions

    func run() throws {
        try audit.execute(directory: directory, label: "audit")
    }
}
