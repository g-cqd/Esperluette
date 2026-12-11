internal import AemiCSSOptimizer
internal import ArgumentParser
internal import EsperluetteAssets
internal import EsperluetteCore
internal import EsperluetteLocalization
internal import Foundation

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
        var cfg = site.configuration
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

        let cacheDirectory = URL(fileURLWithPath: root).appendingPathComponent(".esperluette/cache").path
        let loadedStores = try loadSiteStores(
            site: site,
            root: root,
            cacheDirectory: cacheDirectory,
            includeDrafts: options.includeDrafts
        )
        env.stores = loadedStores
        env.rootDirectory = root

        let (context, pages) = try prepareContextAndPages(
            site: site,
            cfg: &cfg,
            env: &env,
            root: root,
            outPath: outPath,
            stores: loadedStores,
            includeDrafts: options.includeDrafts
        )
        let redirects = loadRedirects(from: URL(fileURLWithPath: root).appendingPathComponent(cfg.paths.redirects).path)

        var allArtifacts: [SiteArtifact] = cfg.autoStageStaticFiles ? conventionalStaticArtifacts() : []
        try SiteBuildContext.$current.withValue(context) {
            allArtifacts.append(contentsOf: try site.artifacts(in: context))
        }
        cfg.additionalKnownPaths.formUnion(discoveredArtifactPaths(from: allArtifacts, rootDirectory: root))

        let buildConfig = SiteBuildConfig(
            configuration: cfg,
            mode: options.debug ? .debug : .release,
            environment: env,
            redirects: redirects,
            cacheDirectory: cacheDirectory
        )

        let report = try SiteBuilder.build(pages: pages, config: buildConfig, outputDirectory: outPath)
        let regeneratePDFs = options.generatePdfs || options.action == "sync-pdfs"
        try SiteBuildContext.$current.withValue(context) {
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

    private static func loadSiteStores<S: Site>(
        site: S,
        root: String,
        cacheDirectory: String,
        includeDrafts: Bool
    ) throws -> SiteStoreRegistry {
        let registrations = site.stores
        DevWatchClassifier.writeStoreWatchedPaths(
            registrations.flatMap(\.watchedPaths),
            rootDirectory: root
        )
        let providerContext = SiteStoreLoader.liveContext(
            rootDirectory: root,
            cacheDirectory: cacheDirectory,
            includeDrafts: includeDrafts
        )
        return try SiteStoreLoader.loadBlocking(registrations, in: providerContext)
    }

    // swiftlint:disable:next function_parameter_count
    private static func prepareContextAndPages<S: Site>(
        site: S,
        cfg: inout SiteConfiguration,
        env: inout EnvironmentValues,
        root: String,
        outPath: String,
        stores: SiteStoreRegistry,
        includeDrafts: Bool
    ) throws -> (SiteBuildContext, [SitePageEntry]) {
        let initialContext = SiteBuildContext(
            rootDirectory: root,
            outputDirectory: outPath,
            configuration: cfg,
            stores: stores,
            includeDrafts: includeDrafts
        )
        try SiteBuildContext.$current.withValue(initialContext) {
            try site.configureBuild(&cfg, in: initialContext)
        }
        let context = SiteBuildContext(
            rootDirectory: root,
            outputDirectory: outPath,
            configuration: cfg,
            cache: initialContext.cache,
            stores: stores,
            includeDrafts: includeDrafts
        )
        let pages = try SiteBuildContext.$current.withValue(context) {
            try site.configureEnvironment(&env, in: context)
            return try site.routes(in: context)
        }
        return (context, pages)
    }
}
