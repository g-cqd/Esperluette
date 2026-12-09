internal import Foundation

/// Concrete ``FontSubsetRunner`` invoking `pyftsubset` (WOFF2/TTF/OTF) or `hb-subset` (TTF/OTF)
/// via direct `Process` `exec` (no shell interpolation) with automatic temporary file cleanup.
public struct ProcessFontSubsetter: FontSubsetRunner {
    public let pyftsubsetPath: String?
    public let hbSubsetPath: String?

    public init(
        pyftsubsetPath: String? = ProcessFontSubsetter.findTool("pyftsubset"),
        hbSubsetPath: String? = ProcessFontSubsetter.findTool("hb-subset")
    ) {
        self.pyftsubsetPath = pyftsubsetPath
        self.hbSubsetPath = hbSubsetPath
    }

    public func subset(
        sourcePath: String,
        unicodeRanges: String,
        pinnedAxes: [String: Double]
    ) async throws(FontSubsetError) -> [UInt8] {
        let isWoff2 = sourcePath.lowercased().hasSuffix(".woff2")
        let tmpOut = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-font-\(UUID().uuidString).woff2")
        defer { try? FileManager.default.removeItem(at: tmpOut) }

        let executable: String
        let args: [String]
        if !isWoff2, let hb = hbSubsetPath {
            executable = hb
            var list = [
                sourcePath, "--unicodes=\(unicodeRanges)", "--layout-features=*", "--output-file=\(tmpOut.path)"
            ]
            if !pinnedAxes.isEmpty {
                let spec = pinnedAxes.sorted(by: { $0.key < $1.key }).map { "\($0.key)=\($0.value)" }
                    .joined(separator: ",")
                list.append("--variations=\(spec)")
            }
            args = list
        } else if let pyft = pyftsubsetPath {
            executable = pyft
            args = [
                sourcePath,
                "--unicodes=\(unicodeRanges)",
                "--flavor=woff2",
                "--layout-features=*",
                "--no-glyph-names",
                "--output-file=\(tmpOut.path)"
            ]
        } else {
            throw .toolUnavailable("Neither pyftsubset nor hb-subset found on PATH")
        }

        let (code, stderr) = try runSubprocess(executable: executable, arguments: args)
        guard code == 0 else {
            throw .subsetFailed(exitCode: code, stderr: stderr)
        }
        do {
            return Array(try Data(contentsOf: tmpOut))
        } catch {
            throw .ioFailed("\(error)")
        }
    }

    private func runSubprocess(executable: String, arguments: [String]) throws(FontSubsetError) -> (Int32, String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        // Scrub ambient secrets from child process environment.
        proc.environment = ["PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"]
        let errPipe = Pipe()
        proc.standardError = errPipe
        proc.standardOutput = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            throw .toolUnavailable("\(executable): \(error)")
        }
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return (proc.terminationStatus, String(decoding: errData, as: UTF8.self))
    }

    public static func findTool(_ name: String) -> String? {
        let candidates = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
