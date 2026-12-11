internal import Dispatch
internal import EsperluetteAssets
internal import EsperluetteCore
internal import EsperluetteSVG
internal import Foundation
internal import Synchronization

extension SiteCLIRunner {
    static func runArtifacts(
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
                case .custom(let fn), .customOutput(_, let fn):
                    try fn(context)
            }
        }
    }

    static func discoveredArtifactPaths(from artifacts: [SiteArtifact], rootDirectory: String) -> Set<String> {
        let fm = FileManager.default
        var paths: Set<String> = []
        for artifact in artifacts {
            switch artifact {
                case .mergeDirectory(let srcRel, let dstRel):
                    let srcDir = "\(rootDirectory)/\(srcRel)"
                    guard fm.fileExists(atPath: srcDir),
                        let files = try? DirectoryProvider<Void>
                            .enumerateFiles(
                                in: srcDir,
                                recursive: true,
                                using: fm
                            )
                    else { continue }
                    let dstPrefix = dstRel.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    for rel in files {
                        let combined = dstPrefix.isEmpty ? rel : "\(dstPrefix)/\(rel)"
                        paths.insert("/\(combined)")
                    }
                case .copyItem(let srcRel, let dstRel):
                    if fm.fileExists(atPath: "\(rootDirectory)/\(srcRel)") {
                        let clean = dstRel.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                        paths.insert("/\(clean)")
                    }
                case .rssFeed(let feedPath, _), .atomFeed(let feedPath, _):
                    let clean = feedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    paths.insert("/\(clean)")
                case .cachedPDFs(_, let makeJobs):
                    for job in makeJobs("http://127.0.0.1:18427") {
                        let name = URL(fileURLWithPath: job.outputPath).lastPathComponent
                        paths.insert("/\(name)")
                    }
                case .openGraph, .custom:
                    break
                case .customOutput(let emittedPaths, _):
                    for path in emittedPaths {
                        paths.insert(RoutePath.normalize(path))
                    }
            }
        }
        return paths
    }

    static func conventionalStaticArtifacts() -> [SiteArtifact] {
        [
            .mergeDirectory(source: "assets", destination: "assets"),
            .mergeDirectory(source: "public", destination: ""),
            .copyItem(source: "favicon.ico", destination: "favicon.ico"),
            .copyItem(source: "favicon.svg", destination: "favicon.svg"),
            .copyItem(source: "apple-touch-icon.png", destination: "apple-touch-icon.png"),
            .copyItem(source: "site.webmanifest", destination: "site.webmanifest")
        ]
    }

    /// Optimizes `.svg` files emitted into `dist/` concurrently (source originals and symlinks are never modified).
    static func optimizeEmittedSVGFiles(in outputDir: String, preset: SVGOptimizePreset) throws {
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

    static func loadRedirects(from path: String) -> [RedirectRule] {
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
}
