internal import ArgumentParser
internal import Foundation
internal import HTTPServer
internal import HTTPTransport

/// Builds, watches `Sources/`, `assets/`, `_posts/`, `public/`, and `_data/`, and serves a site
/// locally via `AemiHTTP` with live reload.
struct DevCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dev",
        abstract: "Watch sources, rebuild automatically, and serve locally with live reload."
    )

    @Option(name: .long, help: "Executable target name to run for builds.")
    var target: String = "Site"

    @Option(name: .shortAndLong, help: "Local TCP port to bind on 127.0.0.1.")
    var port: UInt16 = 8765

    @OptionGroup var output: OutputDirectoryOptions

    func run() async throws {
        try runSiteBuild()
        let watcher = Task { await watchLoop() }
        defer { watcher.cancel() }
        try await ServeCommand.serve(directory: output.directory, port: port, precompressed: false)
    }

    private func watchLoop() async {
        let watchedDirs = ["Sources", "assets", "_posts", "public", "_data"]
        var previous = Self.snapshotMtimes(in: watchedDirs)
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(600))
            let current = Self.snapshotMtimes(in: watchedDirs)
            guard current != previous else { continue }
            previous = current
            print("esperluette dev: change detected, rebuilding...")
            do { try runSiteBuild() } catch { print("esperluette dev: build failed (\(error))") }
        }
    }

    private func runSiteBuild() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "run", target, "build", "--debug", "--output", output.directory]
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 { throw ExitCode(process.terminationStatus) }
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
