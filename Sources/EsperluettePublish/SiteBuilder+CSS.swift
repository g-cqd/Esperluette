internal import AemiCSS
internal import AemiCSSLinter
internal import AemiDigest
internal import AemiIO
internal import AemiKernel
internal import AmpersandCore
internal import Dispatch
internal import EsperluetteAssets
internal import EsperluetteCore
internal import EsperluetteHTML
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
        result = result.replacingOccurrences(of: "content=\"/assets/", with: "content=\"\(cleanPrefix)/assets/")
        return result
    }

    static func markdownPath(forRoute route: String) -> String {
        let trimmed = route.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? "index.md" : "\(trimmed).md"
    }

    static func injectBeforeHeadClose(_ snippet: String, into html: String) -> String {
        guard let range = html.range(of: "</head>", options: .backwards) else { return snippet + html }
        var copy = html
        copy.insert(contentsOf: snippet, at: range.lowerBound)
        return copy
    }

    static func injectBeforeBodyClose(_ snippet: String, into html: String) -> String {
        guard let range = html.range(of: "</body>", options: .backwards) else { return html + snippet }
        var copy = html
        copy.insert(contentsOf: snippet, at: range.lowerBound)
        return copy
    }

    static func writePendingAssetsParallel(
        _ writes: [(bytes: [UInt8], relative: String, compress: Bool)],
        root: String,
        cacheDirectory: String?,
        emitted: inout [String]
    ) throws {
        struct PendingWrite: Sendable {
            let bytes: [UInt8]
            let relative: String
            let compress: Bool
        }
        let snapshot = writes.map { PendingWrite(bytes: $0.bytes, relative: $0.relative, compress: $0.compress) }
        let cas: ContentAddressedStore? = cacheDirectory.map {
            ContentAddressedStore(rootDirectory: URL(fileURLWithPath: $0).appendingPathComponent("cas").path)
        }
        let lock = Lock<([String], (any Error)?)>(([], nil))
        DispatchQueue.concurrentPerform(iterations: snapshot.count) { idx in
            let job = snapshot[idx]
            var localEmitted: [String] = []
            do {
                try writeAsset(
                    job.bytes,
                    relative: job.relative,
                    root: root,
                    compress: job.compress,
                    cas: cas,
                    emitted: &localEmitted
                )
                lock.withLock { $0.0.append(contentsOf: localEmitted) }
            } catch {
                lock.withLock { if $0.1 == nil { $0.1 = error } }
            }
        }
        let (parallelEmitted, writeError) = lock.withLock { $0 }
        if let writeError { throw writeError }
        emitted.append(contentsOf: parallelEmitted.sorted())
    }

    static func writeAsset(
        _ bytes: [UInt8],
        relative: String,
        root: String,
        compress: Bool,
        cas: ContentAddressedStore? = nil,
        emitted: inout [String]
    ) throws {
        let digest = cas == nil ? "" : ContentDigest.sha256Hex(bytes)
        try writeRaw(bytes, relative: relative, root: root, cas: cas, digest: digest, emitted: &emitted)
        guard compress else { return }

        if let cas, bytes.count >= 256 {
            let gzRel = "\(relative).gz"
            let zstRel = "\(relative).zst"
            let brRel = "\(relative).br"
            let gzFull = URL(fileURLWithPath: root).appendingPathComponent(gzRel).path
            let zstFull = URL(fileURLWithPath: root).appendingPathComponent(zstRel).path
            let brFull = URL(fileURLWithPath: root).appendingPathComponent(brRel).path

            let gzHit = try cas.materialize(namespace: "gz-v2", digest: digest, to: gzFull)
            let zstHit = try cas.materialize(namespace: "zst-v2", digest: digest, to: zstFull)
            let brHit = try cas.materialize(namespace: "br-v2", digest: digest, to: brFull)
            if gzHit || zstHit || brHit {
                if gzHit { emitted.append(gzRel) }
                if zstHit { emitted.append(zstRel) }
                if brHit { emitted.append(brRel) }
                return
            }

            let variants = Precompressor.compress(bytes)
            if let gz = variants.gzip {
                try cas.putAndMaterialize(namespace: "gz-v2", digest: digest, bytes: gz, to: gzFull)
                emitted.append(gzRel)
            }
            if let zst = variants.zstd {
                try cas.putAndMaterialize(namespace: "zst-v2", digest: digest, bytes: zst, to: zstFull)
                emitted.append(zstRel)
            }
            if let br = variants.brotli {
                try cas.putAndMaterialize(namespace: "br-v2", digest: digest, bytes: br, to: brFull)
                emitted.append(brRel)
            }
            return
        }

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

    static func writeRaw(
        _ bytes: [UInt8],
        relative: String,
        root: String,
        cas: ContentAddressedStore? = nil,
        digest: String? = nil,
        emitted: inout [String]
    ) throws {
        let fullURL = URL(fileURLWithPath: root).appendingPathComponent(relative)
        if let cas {
            let key = digest ?? ContentDigest.sha256Hex(bytes)
            try cas.putAndMaterialize(namespace: "raw-v1", digest: key, bytes: bytes, to: fullURL.path)
            emitted.append(relative)
            return
        }
        try FileManager.default.createDirectory(
            at: fullURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try AtomicFile.replace(at: fullURL.path, with: bytes)
        emitted.append(relative)
    }

    // swiftlint:disable:next function_parameter_count
    static func emitFinalPages(
        pages: [SitePageEntry],
        finalRenders: [(PageMetadata, RenderedPage, String)?],
        liveIRs: [LiveIR],
        classMap: [CSSClass: String],
        perPageInline: [String: String],
        outputDirectory: String,
        config: SiteBuildConfig,
        state: inout BuildAccumulator,
        findings: inout [AuditFinding]
    ) throws {
        var pendingWrites: [(bytes: [UInt8], relative: String, compress: Bool)] = []
        pendingWrites.reserveCapacity(pages.count * 2)
        for (idx, item) in finalRenders.enumerated() {
            guard let (meta, rendered, optimizedHTML) = item else { continue }
            let entry = pages[idx]
            if let inlineCSS = perPageInline[entry.route.path] {
                validateEmittedCSS(inlineCSS, path: entry.route.path, into: &findings)
            }
            let pageLiveIR = idx < liveIRs.count ? liveIRs[idx] : LiveIR()
            pendingWrites.append(
                contentsOf: prepareEmittedPage(
                    entry: entry,
                    meta: meta,
                    rendered: rendered,
                    baseHTML: optimizedHTML,
                    liveIR: pageLiveIR,
                    classMap: classMap,
                    totalPageCount: pages.count,
                    config: config,
                    state: &state
                )
            )
        }
        try writePendingAssetsParallel(
            pendingWrites,
            root: outputDirectory,
            cacheDirectory: config.cacheDirectory,
            emitted: &state.emitted
        )
    }

    private static func emitAmpersandModuleIfNeeded(
        liveIR: LiveIR,
        classMap: [CSSClass: String],
        precompress: Bool,
        state: inout BuildAccumulator,
        writes: inout [(bytes: [UInt8], relative: String, compress: Bool)]
    ) -> String? {
        guard !liveIR.isEmpty else { return nil }
        let compiled = AmpersandCompiler.compile(liveIR, classMap: classMap, bundleKernel: true)
        let moduleBytes = Array((compiled.javascript + "globalThis.__amp = boot();\n").utf8)
        let relJS = "assets/amp.\(compiled.contentHashPrefix).js"
        if state.emittedScriptPaths.insert(relJS).inserted {
            writes.append((moduleBytes, relJS, precompress))
        }
        return "<script type=\"module\" src=\"/\(relJS)\"></script>"
    }

    private static func recordDiscoveryEntries(
        entry: SitePageEntry,
        meta: PageMetadata,
        rendered: RenderedPage,
        precompress: Bool,
        state: inout BuildAccumulator,
        writes: inout [(bytes: [UInt8], relative: String, compress: Bool)]
    ) {
        let mdRel = markdownPath(forRoute: entry.route.path)
        writes.append((Array(rendered.markdown.utf8), mdRel, precompress))
        let altLocales = entry.route.alternateLocales
        state.sitemapEntries.append(
            SitemapEntry(
                section: entry.section.rawValue,
                path: entry.route.path,
                lastModified: entry.lastModified,
                alternates: altLocales,
                defaultAlternatePath: altLocales[entry.route.defaultLocale]
            )
        )
        state.llmsSummaries.append(
            LLMsPageSummary(
                title: meta.title,
                description: meta.description,
                path: entry.route.path,
                markdownPath: "/\(mdRel)",
                markdownBody: rendered.markdown
            )
        )
    }

    private static func resolvePageAssets(
        _ assets: [SiteAsset],
        precompress: Bool,
        state: inout BuildAccumulator,
        writes: inout [(bytes: [UInt8], relative: String, compress: Bool)]
    ) -> (headTagsHTML: String, allowWasmUnsafeEval: Bool) {
        guard !assets.isEmpty else { return ("", false) }
        let resolved = SiteAssetEmitter.resolve(assets)
        for asset in resolved.assets where state.emittedScriptPaths.insert(asset.relativePath).inserted {
            writes.append((asset.bytes, asset.relativePath, precompress))
        }
        return (resolved.headTagsHTML, resolved.allowWasmUnsafeEval)
    }

    // swiftlint:disable:next function_parameter_count
    static func prepareEmittedPage(
        entry: SitePageEntry,
        meta: PageMetadata,
        rendered: RenderedPage,
        baseHTML: String,
        liveIR: LiveIR,
        classMap: [CSSClass: String],
        totalPageCount: Int,
        config: SiteBuildConfig,
        state: inout BuildAccumulator
    ) -> [(bytes: [UInt8], relative: String, compress: Bool)] {
        var writes: [(bytes: [UInt8], relative: String, compress: Bool)] = []
        let isErrorPage = entry.pageKind.isError
        let htmlRel = emittedHTMLPath(for: entry)
        var tailScripts = ""
        if !isErrorPage {
            if let morph = state.morph { tailScripts += morph.scriptTag }
            if let webMCP = state.webMCP { tailScripts += webMCP.scriptTag }
        }
        if let spec = state.speculation { tailScripts += spec.scriptTag }
        var pageAllowSelfScripts = false
        var pageInlineScriptHashes: [String] = []
        let assetRes = resolvePageAssets(meta.assets, precompress: config.precompress, state: &state, writes: &writes)
        let pageAllowWasmUnsafeEval = liveIR.requiredKernelFeatures.contains(.wasm) || assetRes.allowWasmUnsafeEval
        if let ampTag = emitAmpersandModuleIfNeeded(
            liveIR: liveIR,
            classMap: classMap,
            precompress: config.precompress,
            state: &state,
            writes: &writes
        ) {
            tailScripts += ampTag
            pageAllowSelfScripts = true
        }
        if !meta.scripts.isEmpty {
            let resolved = SiteScriptEmitter.resolve(meta.scripts)
            tailScripts += resolved.scriptTagsHTML
            for asset in resolved.assets where state.emittedScriptPaths.insert(asset.relativePath).inserted {
                writes.append((asset.bytes, asset.relativePath, config.precompress))
            }
            if resolved.requiresRouteCSPOverride {
                pageAllowSelfScripts = pageAllowSelfScripts || resolved.allowSelfScripts
                pageInlineScriptHashes = resolved.inlineScriptHashes
            }
        }
        if baseHTML.contains("data-lqip") {
            let lqip = SEOArtifacts.lqipRevealScript()
            tailScripts = lqip.scriptTag + tailScripts
            state.scriptHashes.append(lqip.cspHash)
        }
        let withHead =
            assetRes.headTagsHTML.isEmpty ? baseHTML : injectBeforeHeadClose(assetRes.headTagsHTML, into: baseHTML)
        let finalHTML = tailScripts.isEmpty ? withHead : injectBeforeBodyClose(tailScripts, into: withHead)
        let mountPrefix = RoutePath.mountPrefix(fromBaseURL: config.siteBaseURL)
        writes.append((Array(applyMountPrefix(finalHTML, prefix: mountPrefix).utf8), htmlRel, config.precompress))

        if !isErrorPage {
            recordDiscoveryEntries(
                entry: entry,
                meta: meta,
                rendered: rendered,
                precompress: config.precompress,
                state: &state,
                writes: &writes
            )
        }

        state.harvester.harvest(finalHTML)
        let cspPath = isErrorPage ? "/\(htmlRel)" : entry.route.path
        var pageStyleHashes: [String] = []
        if let hash = rendered.styleCSPHash {
            if totalPageCount <= 1 { state.styleHashes.append(hash) } else { pageStyleHashes.append(hash) }
        }
        let needsRouteCSP =
            pageAllowSelfScripts || pageAllowWasmUnsafeEval
            || !pageInlineScriptHashes.isEmpty || !pageStyleHashes.isEmpty
        if needsRouteCSP {
            state.routeScriptCSPs.append(
                RouteScriptCSP(
                    path: cspPath,
                    allowSelfScripts: pageAllowSelfScripts,
                    allowWasmUnsafeEval: pageAllowWasmUnsafeEval,
                    scriptHashes: pageInlineScriptHashes,
                    styleHashes: pageStyleHashes
                )
            )
        }
        state.renderedHTMLByPath.append((entry.route.path, finalHTML))
        return writes
    }
}
