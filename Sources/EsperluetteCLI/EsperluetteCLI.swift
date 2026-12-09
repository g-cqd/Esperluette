internal import AemiFileSystem
internal import EsperluettePublish
internal import Foundation
internal import HTTPServer
internal import HTTPTransport

/// Command-line runner for Esperluette (`esperluette check` and `esperluette serve`).
@main
struct EsperluetteCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            printUsage()
            exit(2)
        }
        switch command {
            case "check":
                let exitCode = runCheck(args: Array(args.dropFirst()))
                exit(exitCode)
            case "serve":
                await runServe(args: Array(args.dropFirst()))
            case "--help", "-h", "help":
                printUsage()
            default:
                fputs("esperluette: unknown command '\(command)'\n", stderr)
                printUsage()
                exit(2)
        }
    }

    private static func runCheck(args: [String]) -> Int32 {
        guard let root = args.first else {
            fputs("usage: esperluette check <directory> [--host <hostname>]\n", stderr)
            return 2
        }
        let host = optionValue("--host", in: args) ?? "localhost"
        let walked: DirectoryWalk.Result
        do {
            walked = try DirectoryWalk.walk(root)
        } catch {
            fputs("esperluette check: cannot walk '\(root)': \(error)\n", stderr)
            return 2
        }

        let htmlEntries = walked.entries.filter { $0.kind == .file && $0.relativePath.hasSuffix(".html") }
        let knownPaths = Set(htmlEntries.map { routePath(fromRelative: $0.relativePath) })
        var errorCount = 0
        var warningCount = 0

        for entry in htmlEntries {
            let full = URL(fileURLWithPath: root).appendingPathComponent(entry.relativePath)
            guard let html = try? String(contentsOf: full, encoding: .utf8) else { continue }
            let route = routePath(fromRelative: entry.relativePath)
            let findings = SiteAuditor.auditHTML(html, path: route, siteHost: host, knownPaths: knownPaths)
            for finding in findings {
                let sev = finding.severity == .error ? "error" : "warning"
                if finding.severity == .error { errorCount += 1 } else { warningCount += 1 }
                print("\(entry.relativePath): \(sev): [\(finding.rule)] \(finding.message)")
            }
        }
        print("esperluette check: \(htmlEntries.count) page(s), \(errorCount) error(s), \(warningCount) warning(s)")
        return errorCount > 0 ? 1 : 0
    }

    private static func runServe(args: [String]) async {
        guard let root = args.first else {
            fputs("usage: esperluette serve <directory> [--port <port>]\n", stderr)
            exit(2)
        }
        let port = UInt16(optionValue("--port", in: args) ?? "") ?? 8765
        let files = FileResponder(root: root, precompressed: true)
        let liveReload = LiveReloadMiddleware()
        let responder = files.wrapped(by: liveReload)
        #if canImport(Darwin)
            let backbone: TransportBackbone = .posixKqueue
        #else
            let backbone: TransportBackbone = .posixEpoll
        #endif
        let config = TransportConfiguration(host: "127.0.0.1", port: port, backbone: backbone)
        do {
            let transport = try TransportFactory.make(config)
            let server = HTTPServer(transport: transport, responder: responder, clock: ContinuousClock())
            print("esperluette serve: http://127.0.0.1:\(port)/ (root: \(root), live-reload enabled)")
            try await server.run()
        } catch {
            fputs("esperluette serve: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func optionValue(_ flag: String, in args: [String]) -> String? {
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }

    private static func routePath(fromRelative rel: String) -> String {
        if rel == "index.html" { return "/" }
        if rel.hasSuffix("/index.html") { return "/" + rel.dropLast(11) }
        return "/" + rel
    }

    private static func printUsage() {
        print("usage: esperluette <check|serve> <directory> [--host <host>] [--port <port>]")
    }
}
