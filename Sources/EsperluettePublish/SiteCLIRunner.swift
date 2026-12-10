internal import AemiCSSOptimizer
internal import ArgumentParser
internal import Dispatch
internal import EsperluetteAssets
internal import EsperluetteCore
internal import EsperluetteLocalization
internal import EsperluetteSVG
internal import Foundation
internal import Synchronization

/// Built-in CLI runner powering `@main struct MySite: Site`.
enum SiteCLIRunner {
    struct Options: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "Site",
            abstract: "Build, verify, or sync an Esperluette static website."
        )

        @Flag(name: .long, help: "Emit readable debug class names.")
        var debug: Bool = false

        @Argument(help: "Subcommand: build (default), check, or sync-pdfs.")
        var action: String = "build"

        @Option(name: .shortAndLong, help: "Output directory relative to repository root.")
        var output: String = "dist"

        @Flag(name: .long, help: "Regenerate cached macOS WebKit PDFs.")
        var generatePdfs: Bool = false

        @Option(name: .long, help: "Include draft content entries during build (true/false).")
        var includeDrafts: Bool = false
    }

    static func run<S: Site>(site: S) {
        do {
            let parsed = try Options.parse()
            try execute(site: site, options: parsed)
        } catch {
            Options.exit(withError: error)
        }
    }

    private static func resolveOutputPath(options: Options, root: String, isCheck: Bool, fm: FileManager) -> String {
        if isCheck {
            return fm.temporaryDirectory.appendingPathComponent("esperluette-check-\(UUID().uuidString)").path
        }
        if options.output.hasPrefix("/") {
            return URL(fileURLWithPath: options.output).standardizedFileURL.path
        }
        return URL(fileURLWithPath: root).appendingPathComponent(options.output).standardizedFileURL.path
    }

    private static func execute<S: Site>(site: S, options: Options) throws {
        let fm = FileManager.default
        let root = fm.currentDirectoryPath
        let cfg = site.configuration
        let isCheck = options.action == "check"
        let outPath = resolveOutputPath(options: options, root: root, isCheck: isCheck, fm: fm)
        defer { if isCheck { try? fm.removeItem(atPath: outPath) } }

        var env = EnvironmentValues()
        let catalogURL = URL(fileURLWithPath: root).appendingPathComponent(cfg.paths.catalog)
        if fm.fileExists(atPath: catalogURL.path) {
            let catalog = try StringCatalog.decode(from: Array(try Data(contentsOf: catalogURL)))
            let l10nIssues = catalog.audit(requiredLocales: cfg.supportedLocales)
            if !l10nIssues.isEmpty {
                FileHandle.standardError.write(Data("localization audit failed: \(l10nIssues)\n".utf8))
                throw ExitCode.failure
            }
            var registry = StringCatalogRegistry()
            registry.register(catalog)
            env.stringCatalogs = registry
        }

        let symbolsDir = URL(fileURLWithPath: root).appendingPathComponent(cfg.paths.symbols).path
        if fm.fileExists(atPath: symbolsDir) {
            env.symbols = try SymbolCache(directoryPath: symbolsDir).loadRegistry()
        }

        let redirects = loadRedirects(from: URL(fileURLWithPath: root).appendingPathComponent(cfg.paths.redirects).path)
        let context = SiteBuildContext(
            rootDirectory: root,
            outputDirectory: outPath,
            configuration: cfg,
            includeDrafts: options.includeDrafts
        )
        let pages = try SiteBuildContext.$current.withValue(context) {
            try site.configureEnvironment(&env, in: context)
            return try site.routes(in: context)
        }

        let buildConfig = SiteBuildConfig(
            title: cfg.title,
            summary: cfg.summary,
            siteHost: cfg.host,
            siteBaseURL: cfg.baseURL,
            mode: options.debug ? .debug : .release,
            hosting: cfg.hosting,
            styleSheet: cfg.styleSheet,
            cssOptimization: cfg.cssOptimization,
            environment: env,
            redirects: redirects,
            additionalKnownPaths: cfg.additionalKnownPaths,
            additionalSitemapEntries: cfg.additionalSitemapEntries,
            additionalLLMsSections: cfg.additionalLLMsSections,
            agentDiscovery: cfg.agentDiscovery,
            features: cfg.features,
            cacheDirectory: URL(fileURLWithPath: root).appendingPathComponent(".esperluette/cache").path
        )

        let report = try SiteBuilder.build(pages: pages, config: buildConfig, outputDirectory: outPath)
        let regeneratePDFs = options.generatePdfs || options.action == "sync-pdfs"
        var allArtifacts: [SiteArtifact] = cfg.autoStageStaticFiles ? conventionalStaticArtifacts() : []
        try SiteBuildContext.$current.withValue(context) {
            allArtifacts.append(contentsOf: try site.artifacts(in: context))
            try runArtifacts(allArtifacts, context: context, regeneratePDFs: regeneratePDFs)
        }
        if cfg.features.optimizeSVGs {
            try optimizeEmittedSVGFiles(in: outPath, preset: cfg.features.svgPreset)
        }
        let assetFindings = SiteAuditor.auditEmittedAssets(inOutputDirectory: outPath)
        let allFindings = report.auditFindings + assetFindings

        for finding in allFindings {
            print("[\(finding.severity)] \(finding.path) (\(finding.rule)): \(finding.message)")
        }
        let cssSummary =
            report.cssStats.map {
                " | CSS: \($0.liveRuleCount)/\($0.inputRuleCount) rules, \($0.factoredGroupCount) factored, \($0.sharedBytes)B shared + \($0.totalInlineBytes)B inline"
            } ?? ""
        print(
            "Built \(cfg.host) -> \(isCheck ? "(check)" : options.output + "/") "
                + "(\(pages.count) pages, \(report.emittedFiles.count) files, \(allFindings.count) findings\(cssSummary))"
        )
        if allFindings.contains(where: { $0.severity == .error }) { throw ExitCode.failure }
    }

    private static func runArtifacts(
        _ artifacts: [SiteArtifact],
        context: SiteBuildContext,
        regeneratePDFs: Bool
    ) throws {
        let fm = FileManager.default
        for artifact in artifacts {
            switch artifact {
                case .mergeDirectory(let srcRel, let dstRel):
                    let srcDir = "\(context.rootDirectory)/\(srcRel)"
                    let dstDir = "\(context.outputDirectory)/\(dstRel)"
                    guard fm.fileExists(atPath: srcDir) else { continue }
                    try fm.createDirectory(atPath: dstDir, withIntermediateDirectories: true)
                    for item in try fm.contentsOfDirectory(atPath: srcDir) {
                        try replaceCopiedItem(from: "\(srcDir)/\(item)", to: "\(dstDir)/\(item)", using: fm)
                    }
                case .copyItem(let srcRel, let dstRel):
                    try replaceCopiedItem(
                        from: "\(context.rootDirectory)/\(srcRel)",
                        to: "\(context.outputDirectory)/\(dstRel)",
                        using: fm
                    )
                case .openGraph(let cards):
                    try OpenGraphGenerator.generate(
                        cards,
                        cacheDirectory: "\(context.rootDirectory)/.esperluette/og-cache"
                    )
                case .rssFeed(let feedPath, let items):
                    try emitFeed(isAtom: false, path: feedPath, items: items, context: context)
                case .atomFeed(let feedPath, let items):
                    try emitFeed(isAtom: true, path: feedPath, items: items, context: context)
                case .cachedPDFs(let cacheRel, let makeJobs):
                    try syncPDFs(
                        cacheDir: "\(context.rootDirectory)/\(cacheRel)",
                        outputDir: context.outputDirectory,
                        regenerate: regeneratePDFs,
                        makeJobs: makeJobs
                    )
                case .custom(let fn):
                    try fn(context)
            }
        }
    }

    private static func conventionalStaticArtifacts() -> [SiteArtifact] {
        [
            .mergeDirectory(source: "assets", destination: "assets"),
            .mergeDirectory(source: "public", destination: ""),
            .copyItem(source: "favicon.ico", destination: "favicon.ico"),
            .copyItem(source: "favicon.svg", destination: "favicon.svg"),
            .copyItem(source: "apple-touch-icon.png", destination: "apple-touch-icon.png"),
            .copyItem(source: "site.webmanifest", destination: "site.webmanifest")
        ]
    }

    private static func emitFeed(
        isAtom: Bool,
        path feedPath: String,
        items: [FeedItem],
        context: SiteBuildContext
    ) throws {
        let channel = FeedChannel(configuration: context.configuration, feedPath: feedPath)
        let xml =
            isAtom
            ? FeedGenerator.renderAtom(channel: channel, items: items)
            : FeedGenerator.renderRSS(channel: channel, items: items)
        let clean = feedPath.hasPrefix("/") ? String(feedPath.dropFirst()) : feedPath
        let dstURL = URL(fileURLWithPath: context.outputDirectory).appendingPathComponent(clean)
        try FileManager.default.createDirectory(
            at: dstURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try xml.write(to: dstURL, atomically: true, encoding: .utf8)
    }

    private static func replaceCopiedItem(from src: String, to dst: String, using fm: FileManager) throws {
        guard fm.fileExists(atPath: src) else { return }
        if fm.fileExists(atPath: dst) { try fm.removeItem(atPath: dst) }
        try fm.createDirectory(
            atPath: URL(fileURLWithPath: dst).deletingLastPathComponent().path,
            withIntermediateDirectories: true
        )
        try fm.copyItem(atPath: src, toPath: dst)
    }

    /// Optimizes `.svg` files emitted into `dist/` concurrently (source originals and symlinks are never modified).
    private static func optimizeEmittedSVGFiles(in outputDir: String, preset: SVGOptimizePreset) throws {
        let rootURL = URL(fileURLWithPath: outputDir, isDirectory: true)
        guard
            let enumerator = FileManager.default.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isSymbolicLinkKey]
            )
        else { return }
        var svgURLs: [URL] = []
        for case let fileURL as URL in enumerator where fileURL.pathExtension.lowercased() == "svg" {
            let isLink = (try? fileURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink ?? false
            if !isLink { svgURLs.append(fileURL) }
        }
        guard !svgURLs.isEmpty else { return }
        let options = SVGOptimizeOptions.preset(preset)
        let cache = SVGOptimizationCache()
        let firstError = Mutex<(any Error)?>(nil)
        let urls = svgURLs
        DispatchQueue.concurrentPerform(iterations: urls.count) { idx in
            let fileURL = urls[idx]
            guard let source = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
            let optimized = cache.optimize(source, options: options)
            if optimized.utf8.count < source.utf8.count {
                do {
                    try optimized.write(to: fileURL, atomically: true, encoding: .utf8)
                } catch {
                    firstError.withLock { if $0 == nil { $0 = error } }
                }
            }
        }
        if let err = firstError.withLock({ $0 }) { throw err }
    }

    private static func syncPDFs(
        cacheDir: String,
        outputDir: String,
        regenerate: Bool,
        makeJobs: (String) -> [PDFExportJob]
    ) throws {
        let fm = FileManager.default
        let probeJobs = makeJobs("http://127.0.0.1:18427")
        let names = probeJobs.map { URL(fileURLWithPath: $0.outputPath).lastPathComponent }
        let allCached = names.allSatisfy { fm.fileExists(atPath: "\(cacheDir)/\($0)") }

        #if os(macOS)
            if regenerate || (!allCached && PDFExporter.isSupported) {
                let port = 18_427
                let server = Process()
                server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                server.arguments = ["-m", "http.server", "\(port)", "--bind", "127.0.0.1", "--directory", outputDir]
                server.standardOutput = FileHandle.nullDevice
                server.standardError = FileHandle.nullDevice
                try server.run()
                defer {
                    server.terminate()
                    server.waitUntilExit()
                }
                Thread.sleep(forTimeInterval: 0.4)
                let jobs = makeJobs("http://127.0.0.1:\(port)")
                let reports = try MainActor.assumeIsolated { try PDFExporter.export(jobs) }
                for rep in reports {
                    let name = URL(fileURLWithPath: rep.outputPath).lastPathComponent
                    print("Generated PDF \(name): \(rep.pageCount) page(s), \(rep.characterCount) chars")
                }
            }
        #endif

        for name in names {
            try replaceCopiedItem(from: "\(cacheDir)/\(name)", to: "\(outputDir)/\(name)", using: fm)
        }
    }

    private static func loadRedirects(from path: String) -> [RedirectRule] {
        guard let raw = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        return raw.split(separator: "\n")
            .compactMap { line -> RedirectRule? in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }
                let parts = trimmed.split { $0 == " " || $0 == "\t" }
                guard parts.count >= 2 else { return nil }
                let status = parts.count >= 3 ? (Int(parts[2]) ?? 301) : 301
                return RedirectRule(from: String(parts[0]), to: String(parts[1]), status: status)
            }
    }
}
