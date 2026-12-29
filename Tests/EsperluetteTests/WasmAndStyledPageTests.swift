import AemiCSS
import AemiCSSOptimizer
import AmpersandCore
import EsperluetteAssets
import EsperluetteCore
import EsperluetteHTML
import EsperluettePublish
import Foundation
import Testing

@Suite("Esperluette · Static .wasm Assets, Per-Page AemiCSS StyleSheet & Ampersand WASM/CodeEditor")
struct WasmAndStyledPageTests {
    private static let editorShellClass = CSSClass("pg-editor-shell")
    private static let outputBoxClass = CSSClass("pg-output-box")
    private static let kwTokClass = CSSClass("tok-keyword")
    private static let numTokClass = CSSClass("tok-number")
    // Valid minimal WebAssembly binary header (`\0asm` magic + version 1).
    private static let minimalWasmBytes: [UInt8] = [0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00]

    private struct PlaygroundPage: StyledPage {
        static let routePath = "/playground"

        var styleSheet: StyleSheet? {
            StyleSheet {
                Rule(WasmAndStyledPageTests.editorShellClass) { display(.grid) }
                Rule(WasmAndStyledPageTests.outputBoxClass) { color(.hex("#0f172a")) }
                Rule(WasmAndStyledPageTests.kwTokClass) { color(.hex("#7c3aed")) }
                Rule(WasmAndStyledPageTests.numTokClass) { color(.hex("#0284c7")) }
            }
        }

        var metadata: PageMetadata {
            PageMetadata(
                title: "WASM Playground",
                description: "Interactive client-side WASM playground using Esperluette + Ampersand.",
                assets: [
                    .wasm(
                        path: "al-playground.wasm",
                        bytes: WasmAndStyledPageTests.minimalWasmBytes,
                        identifier: "al-wasm",
                        preload: true
                    )
                ]
            )
        }

        var body: some View {
            let source = Signal("code", initial: "fun main() -> i32 { 42 }")
            let output = Signal("out", initial: "Ready")
            let status = Signal("status", initial: "idle")
            let error = Signal("err", initial: "")
            let rules = [
                CodeTokenRule(tokenClass: WasmAndStyledPageTests.kwTokClass, pattern: #"\b(?:fun|let|var)\b"#),
                CodeTokenRule(tokenClass: WasmAndStyledPageTests.numTokClass, pattern: #"\b[0-9]+\b"#)
            ]
            main {
                h1("Playground")
                LiveCodeEditor(
                    id: "al-editor",
                    code: source,
                    label: "AL source editor",
                    tabWidth: 4,
                    rules: rules,
                    containerClasses: [WasmAndStyledPageTests.editorShellClass]
                )
                LiveButton(
                    "Run",
                    id: "run-wasm",
                    onClick: .invokeWasm(
                        LiveWasmInvocation(
                            module: "al-wasm",
                            function: "al_eval",
                            input: source.node,
                            resultSignal: output.id,
                            statusSignal: status.id,
                            errorSignal: error.id
                        )
                    )
                )
                LiveText(output, id: "wasm-out", classes: [WasmAndStyledPageTests.outputBoxClass])
                LiveText(status, id: "wasm-status")
                LiveText(error, id: "wasm-err")
            }
        }
    }

    private struct StaticDocsPage: Page {
        static let routePath = "/docs"

        var metadata: PageMetadata {
            PageMetadata(title: "Docs", description: "Pure zero-JS static documentation page.")
        }

        var body: some View {
            main {
                h1("Docs")
                p("Zero JavaScript, zero WASM.")
            }
        }
    }

    @Test("SiteBuilder emits fingerprinted .wasm, MIME header, route CSP, external CSS & Ampersand WASM/CodeEditor")
    func endToEndWasmStyledPageAndAmpersandEditor() throws {
        let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("esperluette-wasm-editor-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let config = SiteBuildConfig(
            title: "AL Site",
            summary: "Verifies .wasm assets, per-page StyleSheet, and Ampersand WASM + CodeEditor.",
            siteHost: "al-lang.dev",
            siteBaseURL: "https://al-lang.dev",
            mode: .release,
            hosting: .genericStatic,
            styleSheet: StyleSheet(),
            cssOptimization: CSSOptimizationOptions(
                pruneUnusedRules: true,
                bundling: .sharedOnly,
                compactClasses: true
            )
        )
        let pages = [
            SitePageEntry(
                PlaygroundPage(),
                route: RouteContext(siteHost: "al-lang.dev", siteBaseURL: "https://al-lang.dev", path: "/playground")
            ),
            SitePageEntry(
                StaticDocsPage(),
                route: RouteContext(siteHost: "al-lang.dev", siteBaseURL: "https://al-lang.dev", path: "/docs")
            )
        ]

        let report = try SiteBuilder.build(pages: pages, config: config, outputDirectory: tmpDir.path)
        let errors = report.auditFindings.filter { $0.severity == .error }
        #expect(errors.isEmpty, "Unexpected audit errors: \(errors)")

        // 1. Fingerprinted `.wasm` emitted under `assets/wasm/` with exact binary bytes + `application/wasm` in `_headers`.
        let wasmRel = report.emittedFiles.first {
            $0.hasPrefix("assets/wasm/al-playground.") && $0.hasSuffix(".wasm")
        }
        #expect(wasmRel != nil)
        if let wasmRel {
            let writtenBytes = try [UInt8](Data(contentsOf: tmpDir.appendingPathComponent(wasmRel)))
            #expect(writtenBytes == Self.minimalWasmBytes)
        }

        // 2. Per-page `AemiCSS.StyleSheet` merged cleanly into external shared CSS (zero inline `<style>` tags!).
        let pgHTML = try String(contentsOf: tmpDir.appendingPathComponent("playground/index.html"), encoding: .utf8)
        let docsHTML = try String(contentsOf: tmpDir.appendingPathComponent("docs/index.html"), encoding: .utf8)
        #expect(!pgHTML.contains("<style>"), "Per-page StyleSheet must emit into external CSS, not inline <style>")
        #expect(pgHTML.contains(#"<link rel="stylesheet" href="/assets/s."#))
        #expect(pgHTML.contains(#"<meta name="es-wasm:al-wasm" content="/assets/wasm/al-playground."#))
        #expect(pgHTML.contains(#"<link rel="preload" href="/assets/wasm/al-playground."#))
        #expect(!docsHTML.contains("es-wasm:"))

        let cssRel = report.emittedFiles.first { $0.hasPrefix("assets/s.") && $0.hasSuffix(".css") }
        #expect(cssRel != nil)
        if let cssRel {
            let css = try String(contentsOf: tmpDir.appendingPathComponent(cssRel), encoding: .utf8)
            // Both page layout classes AND dynamic token classes (`tok-keyword`, `tok-number`) survived pruning!
            #expect(css.contains("#7c3aed"))
            #expect(css.contains("#0284c7"))
            #expect(css.contains("display:grid"))
        }

        // 3. CSP: global `/*` never grants `'self'` or `'wasm-unsafe-eval'` (only speculation-rules hash if present);
        //    `/playground` gets route-scoped `'self' 'wasm-unsafe-eval'`; `/*.wasm` gets `application/wasm`.
        let headers = try String(contentsOf: tmpDir.appendingPathComponent("_headers"), encoding: .utf8)
        let globalSection = headers.components(separatedBy: "\n\n").first ?? ""
        #expect(!globalSection.contains("script-src 'self'"))
        #expect(!globalSection.contains("wasm-unsafe-eval"))
        #expect(headers.contains("/*.wasm\n  Content-Type: application/wasm"))
        #expect(headers.contains("/playground\n  ! Content-Security-Policy\n  Content-Security-Policy:"))
        #expect(headers.contains("script-src 'self' 'wasm-unsafe-eval'"))

        // 4. Compiled Ampersand ES module includes streaming WASM loader + zero-innerHTML code editor, only on `/playground`.
        #expect(pgHTML.contains(#"<script type="module" src="/assets/amp."#))
        #expect(!docsHTML.contains(#"/assets/amp."#))
        let ampRel = report.emittedFiles.first { $0.hasPrefix("assets/amp.") && $0.hasSuffix(".js") }
        #expect(ampRel != nil)
        if let ampRel {
            let js = try String(contentsOf: tmpDir.appendingPathComponent(ampRel), encoding: .utf8)
            #expect(js.contains("WebAssembly.instantiateStreaming"))
            #expect(js.contains("invokeWasm"))
            #expect(js.contains("mountCodeEditor"))
            #expect(js.contains("createDocumentFragment"))
            #expect(js.contains("textContent"))
            #expect(!js.contains("innerHTML"))
            #expect(!js.contains("outerHTML"))
            #expect(!js.contains("eval("))
            #expect(js.contains("\"al_eval\""))
        }
    }

    @Test("SiteAssetEmitter resolves fingerprinted paths, SRI hashes, and precompressed large WASM siblings")
    func siteAssetEmitterAndPrecompression() throws {
        let bigWasm = Self.minimalWasmBytes + Array(repeating: UInt8(0x01), count: 512)
        let resolved = SiteAssetEmitter.resolve([
            .wasm(path: "compiler.wasm", bytes: bigWasm, identifier: "al", preload: false)
        ])
        #expect(resolved.allowWasmUnsafeEval)
        #expect(resolved.requiresRouteCSPOverride)
        #expect(resolved.assets.count == 1)
        #expect(resolved.assets[0].relativePath.hasPrefix("assets/wasm/compiler."))
        #expect(resolved.assets[0].relativePath.hasSuffix(".wasm"))
        #expect(resolved.assets[0].contentType == "application/wasm")
        #expect(resolved.assets[0].sriIntegrity.hasPrefix("sha256-"))
        #expect(resolved.resolvedURLsByName["al"] == resolved.assets[0].publicURL)

        // Verify precompressed siblings (.gz / .br / .zst) emit cleanly for compressible WASM binaries via SiteBuilder.build.
        struct BigWasmPage: Page {
            static let routePath = "/big-wasm"
            let wasm: [UInt8]
            var metadata: PageMetadata {
                PageMetadata(
                    title: "Big WASM",
                    description: "Precompressed static WASM asset verification.",
                    assets: [.wasm(path: "compiler.wasm", bytes: wasm, identifier: "al")]
                )
            }
            var body: some View { main { h1("Big WASM") } }
        }
        let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("esperluette-wasm-precomp-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let config = SiteBuildConfig(
            title: "Precomp",
            summary: "Precompression check",
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            mode: .release,
            hosting: .genericStatic,
            precompress: true
        )
        let route = RouteContext(siteHost: "example.com", siteBaseURL: "https://example.com", path: "/big-wasm")
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(BigWasmPage(wasm: bigWasm), route: route)],
            config: config,
            outputDirectory: tmpDir.path
        )
        #expect(report.emittedFiles.contains(resolved.assets[0].relativePath))
        #expect(report.emittedFiles.contains("\(resolved.assets[0].relativePath).gz"))
        #expect(report.emittedFiles.contains("\(resolved.assets[0].relativePath).zst"))
        if Precompressor.isBrotliAvailable {
            #expect(report.emittedFiles.contains("\(resolved.assets[0].relativePath).br"))
        }

        // Verify subpath mount prefix rewrites BOTH preload href AND es-wasm meta content cleanly.
        let subDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("esperluette-wasm-subpath-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: subDir) }
        let subConfig = SiteBuildConfig(
            title: "Subpath",
            summary: "Subpath es-wasm check",
            siteHost: "g-cqd.github.io",
            siteBaseURL: "https://g-cqd.github.io/al",
            mode: .release,
            hosting: .githubPages
        )
        let subRoute = RouteContext(
            siteHost: "g-cqd.github.io",
            siteBaseURL: "https://g-cqd.github.io/al",
            path: "/big-wasm"
        )
        _ = try SiteBuilder.build(
            pages: [SitePageEntry(BigWasmPage(wasm: bigWasm), route: subRoute)],
            config: subConfig,
            outputDirectory: subDir.path
        )
        let subHTML = try String(contentsOfFile: "\(subDir.path)/big-wasm/index.html", encoding: .utf8)
        #expect(subHTML.contains("content=\"/al/assets/wasm/"))
        #expect(!subHTML.contains("content=\"/assets/al/"))
    }
}
