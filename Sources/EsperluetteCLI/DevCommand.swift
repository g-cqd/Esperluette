internal import ArgumentParser
internal import Foundation
internal import HTTPServer
internal import HTTPTransport

/// Builds, watches `Sources/`, `content/`, `assets/`, `_posts/`, `public/`, `data/`, and `_data/`,
/// and serves a site locally via `AemiHTTP` with live reload and an in-browser build error overlay.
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

    @OptionGroup var output: OutputDirectoryOptions

    func run() async throws {
        if let failure = runSiteBuild() {
            writeErrorOverlay(message: failure)
        }
        let watcher = Task { await watchLoop() }
        defer { watcher.cancel() }
        try await ServeCommand.serve(directory: output.directory, port: port, precompressed: false)
    }

    private func watchLoop() async {
        let watchedDirs = ["Sources", "content", "assets", "_posts", "public", "data", "_data"]
        var previous = Self.snapshotMtimes(in: watchedDirs)
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            let current = Self.snapshotMtimes(in: watchedDirs)
            guard current != previous else { continue }
            previous = current
            print("esperluette dev: change detected, rebuilding...")
            if let failure = runSiteBuild() {
                print("esperluette dev: build failed")
                writeErrorOverlay(message: failure)
            }
        }
    }

    private func runSiteBuild() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        var args = ["swift", "run", target, "build", "--debug", "--output", output.directory]
        if includeDrafts { args += ["--include-drafts", "true"] }
        process.arguments = args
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
            return "Failed to launch build: \(error)"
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
            <!doctype html><html lang="en"><head><meta charset="utf-8"><title>Esperluette Build Error</title>            <style>body{margin:0;padding:2rem;background:#161618;color:#f4f4f5;            font:14px/1.6 ui-monospace,SFMono-Regular,Menlo,monospace}            h1{margin:0 0 1rem;font-size:1.1rem;color:#fb7185}            pre{padding:1rem;border-radius:10px;background:#09090b;border:1px solid #3f3f46;            white-space:pre-wrap;overflow:auto}</style></head>            <body><h1>Esperluette dev build failed — save a file to retry</h1><pre>\(escaped)</pre></body></html>
            """
    }

    private static func snapshotMtimes(in directories: [String]) -> [String: Date] {
        let fm = FileManager.default
        let root = fm.currentDirectoryPath
        var out: [String: Date] = [:]
        for rel in directories {
            let dirURL = URL(fileURLWithPath: root).appendingPathComponent(rel)
            guard fm.fileExists(atPath: dirURL.path),
                let en = fm.enumerator(at: dirURL, includingPropertiesForKeys: [.contentModificationDateKey])
            else { continue }
            for case let fileURL as URL in en {
                if let mtime = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                {
                    out[fileURL.path] = mtime
                }
            }
        }
        return out
    }
}
