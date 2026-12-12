internal import ArgumentParser
internal import EsperluettePublish
internal import Foundation
internal import HTTPServer
internal import HTTPTransport

/// Builds, watches Swift sources and content/assets, and serves a site locally via `AemiHTTP`
/// with live reload, zero-recompile content regeneration, and an in-browser build error overlay.
struct DevCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dev",
        abstract: "Watch sources, rebuild automatically, and serve locally with live reload."
    )

    @Option(name: .long, help: "Executable target name to run for builds.")
    var target: String = "Site"

    @Option(name: .shortAndLong, help: "Local TCP port to bind on 127.0.0.1.")
    var port: UInt16 = 8765

    @Flag(name: .long, inversion: .prefixedNo, help: "Include draft posts during local dev builds.")
    var includeDrafts: Bool = true

    @Flag(name: .long, help: "Run a live Ampersand server target with incremental rebuild & SSE hot reload.")
    var live: Bool = false

    @OptionGroup var output: OutputDirectoryOptions

    func run() async throws {
        if live {
            try await runLiveServerLoop()
            return
        }
        var binaryPath = Self.resolveDebugBinaryPath(target: target)
        if let failure = runSiteBuild(recompile: true, binaryPath: &binaryPath) {
            writeErrorOverlay(message: failure)
        }
        let watcher = Task { await watchLoop(initialBinaryPath: binaryPath) }
        defer { watcher.cancel() }
        try await ServeCommand.serve(directory: output.directory, port: port, precompressed: false)
    }

    private func runLiveServerLoop() async throws {
        let swiftPaths = ["Sources", "Package.swift"]
        let assetPaths = ["assets", "public", "styles"]
        var child: Process?
        defer {
            child?.terminate()
            child?.waitUntilExit()
        }

        func rebuildAndRestart() {
            print("esperluette dev --live: building '\(target)'...")
            if let failure = runProcess(
                executable: "/usr/bin/env",
                arguments: ["swift", "build", "--product", target]
            ) {
                print("esperluette dev --live: build failed (save a file to retry):\n\(failure)")
                return
            }
            guard let bin = Self.resolveDebugBinaryPath(target: target),
                FileManager.default.isExecutableFile(atPath: bin)
            else {
                print("esperluette dev --live: could not locate executable '\(target)'")
                return
            }
            if let prev = child, prev.isRunning {
                prev.terminate()
                prev.waitUntilExit()
            }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: bin)
            var env = ProcessInfo.processInfo.environment
            env["AMPERSAND_DEV"] = "1"
            env["PORT"] = String(port)
            proc.environment = env
            do {
                try proc.run()
                child = proc
                print(
                    "esperluette dev --live: running '\(target)' on http://127.0.0.1:\(port)/ (hot reload + CSS HMR active)"
                )
            } catch {
                print("esperluette dev --live: failed to start '\(bin)': \(error)")
            }
        }

        func notifyInstantCSSHMR() {
            guard let url = URL(string: "http://127.0.0.1:\(port)/__amp_hmr/css") else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 1.0
            Task {
                _ = try? await URLSession.shared.data(for: req)
                print("esperluette dev --live: CSS HMR pushed (no Swift rebuild)")
            }
        }

        rebuildAndRestart()
        var prevSwift = Self.snapshotMtimes(for: swiftPaths)
        var prevAssets = Self.snapshotMtimes(for: assetPaths)
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(250))
            let curSwift = Self.snapshotMtimes(for: swiftPaths)
            let curAssets = Self.snapshotMtimes(for: assetPaths)
            if curSwift != prevSwift {
                prevSwift = curSwift
                prevAssets = curAssets
                rebuildAndRestart()
            } else if curAssets != prevAssets {
                prevAssets = curAssets
                notifyInstantCSSHMR()
            }
        }
    }

    private func watchLoop(initialBinaryPath: String?) async {
        var binaryPath = initialBinaryPath
        let root = FileManager.default.currentDirectoryPath
        var watchedPaths = DevWatchClassifier.resolvedWatchedPaths(rootDirectory: root)
        var previous = Self.snapshotMtimes(for: watchedPaths)
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(400))
            let current = Self.snapshotMtimes(for: watchedPaths)
            let kind = DevWatchClassifier.classify(previous: previous, current: current)
            guard kind != .none else { continue }

            let recompile = (kind == .swiftSources)
            if recompile {
                print("esperluette dev: Swift/catalog change detected, rebuilding...")
            } else {
                print("esperluette dev: content/asset change detected, regenerating (no Swift recompile)...")
            }
            if let failure = runSiteBuild(recompile: recompile, binaryPath: &binaryPath) {
                print("esperluette dev: build failed")
                writeErrorOverlay(message: failure)
            }
            watchedPaths = DevWatchClassifier.resolvedWatchedPaths(rootDirectory: root)
            previous = Self.snapshotMtimes(for: watchedPaths)
        }
    }

    private func runSiteBuild(recompile: Bool, binaryPath: inout String?) -> String? {
        let fm = FileManager.default
        let hasBinary = binaryPath.map { fm.isExecutableFile(atPath: $0) } ?? false

        if recompile || !hasBinary {
            if let compileFailure = runProcess(
                executable: "/usr/bin/env",
                arguments: ["swift", "build", "--product", target]
            ) {
                return compileFailure
            }
            binaryPath = Self.resolveDebugBinaryPath(target: target)
        }

        var siteArgs = ["build", "--debug", "--output", output.directory]
        if includeDrafts { siteArgs += ["--include-drafts", "true"] }

        if let bin = binaryPath, fm.isExecutableFile(atPath: bin) {
            return runProcess(executable: bin, arguments: siteArgs)
        }
        return runProcess(
            executable: "/usr/bin/env",
            arguments: ["swift", "run", target] + siteArgs
        )
    }

    private func runProcess(executable: String, arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardError = pipe
        do {
            try process.run()
            let errData = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if process.terminationStatus == 0 { return nil }
            let text = String(decoding: errData, as: UTF8.self)
            return text.isEmpty ? "Build exited with code \(process.terminationStatus)" : text
        } catch {
            return "Failed to launch \(executable): \(error)"
        }
    }

    private static func resolveDebugBinaryPath(target: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "build", "--show-bin-path"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let binDir = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !binDir.isEmpty else { return nil }
            return URL(fileURLWithPath: binDir).appendingPathComponent(target).path
        } catch {
            return nil
        }
    }

    private func writeErrorOverlay(message: String) {
        let fm = FileManager.default
        let outURL = URL(fileURLWithPath: output.directory)
        try? fm.createDirectory(at: outURL, withIntermediateDirectories: true)
        let html = Self.renderErrorOverlayHTML(message: message)
        try? Data(html.utf8).write(to: outURL.appendingPathComponent("index.html"), options: .atomic)
    }

    static func renderErrorOverlayHTML(message: String) -> String {
        let escaped =
            message
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return """
            <!doctype html><html lang="en"><head><meta charset="utf-8"><title>Esperluette Build Error</title>\
            <style>body{margin:0;padding:2rem;background:#161618;color:#f4f4f5;\
            font:14px/1.6 ui-monospace,SFMono-Regular,Menlo,monospace}\
            h1{margin:0 0 1rem;font-size:1.1rem;color:#fb7185}\
            pre{padding:1rem;border-radius:10px;background:#09090b;border:1px solid #3f3f46;\
            white-space:pre-wrap;overflow:auto}</style></head>\
            <body><h1>Esperluette dev build failed — save a file to retry</h1><pre>\(escaped)</pre></body></html>
            """
    }

    private static func snapshotMtimes(for paths: [String]) -> [String: Double] {
        let fm = FileManager.default
        let root = fm.currentDirectoryPath
        let rootPrefix = root.hasSuffix("/") ? root : "\(root)/"
        var out: [String: Double] = [:]
        for rel in paths {
            let fullURL = URL(fileURLWithPath: root).appendingPathComponent(rel)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: fullURL.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                if let mtime = (try? fullURL.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                {
                    out[rel] = mtime.timeIntervalSince1970
                }
                continue
            }
            guard let en = fm.enumerator(at: fullURL, includingPropertiesForKeys: [.contentModificationDateKey])
            else { continue }
            for case let fileURL as URL in en {
                if let mtime = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                {
                    let relative =
                        fileURL.path.hasPrefix(rootPrefix)
                        ? String(fileURL.path.dropFirst(rootPrefix.count))
                        : fileURL.path
                    out[relative] = mtime.timeIntervalSince1970
                }
            }
        }
        return out
    }
}
