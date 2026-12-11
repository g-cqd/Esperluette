internal import AemiJSON
internal import ArgumentParser
internal import EsperluetteSVG
internal import Foundation

/// CLI subcommand: `esperluette optimize-svg <input>` — optimizes SVG files or directories
/// using SIMD/Accelerate-accelerated curve & point reduction + DP path encoding.
struct OptimizeSVGCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "optimize-svg",
        abstract: "Optimize SVG paths and shapes by reducing points and curves with bounded geometric error."
    )

    @Argument(help: "Input SVG file or directory.")
    var input: String

    @Flag(name: .shortAndLong, help: "Overwrite input SVG file(s) in place.")
    var inPlace: Bool = false

    @Flag(name: .long, help: "Use greedy-optimal cubic subdivision (fewer segments, slower).")
    var optimal: Bool = false

    @Flag(name: .long, help: "Prefer native SVG 2 primitives (<circle>, <ellipse>, <rect rx>) over <path>.")
    var preferPrimitives: Bool = false

    @Flag(name: .long, help: "Emit machine-readable JSON stats report.")
    var json: Bool = false

    @Option(name: .shortAndLong, help: "Output file path (defaults to stdout unless --in-place).")
    var output: String?

    @Option(
        name: .long,
        help: "Named preset: tight (auto), crisp (0.06% viewBox, >=99.85% match), or balanced (0.15%)."
    )
    var preset: String = "tight"

    @Option(name: .shortAndLong, help: "Fixed decimal precision (omit for scale-relative auto precision).")
    var precision: Int?

    @Option(name: .shortAndLong, help: "Maximum geometric error tolerance in user units.")
    var tolerance: Double?

    @Option(name: .long, help: "Kernel backend: simd (NEON/AVX2/SSE2), accelerate (vDSP), or scalar.")
    var backend: String = "simd"

    func run() async throws {
        let resolvedPreset = SVGOptimizePreset(rawValue: preset.lowercased()) ?? .tight
        let resolvedBackend = SVGKernelBackend(rawValue: backend.lowercased()) ?? .simd
        var options = SVGOptimizeOptions.preset(resolvedPreset, backend: resolvedBackend)
        if let precision { options.precision = .fixed(precision) }
        if let tolerance { options.tolerance = tolerance }
        if optimal { options.optimalSubdivision = true }
        options.preferPrimitives = preferPrimitives

        let url = URL(fileURLWithPath: input)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
            throw ValidationError("Path not found: \(input)")
        }

        let files: [URL] = isDir.boolValue ? collectSVGFiles(in: url) : [url]
        var totals = (origB: 0, optB: 0, origC: 0, optC: 0, origP: 0, optP: 0, paths: 0)

        for fileURL in files {
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            let result = SVGOptimizer.optimizeDocument(source, options: options)
            if inPlace {
                try result.output.write(to: fileURL, atomically: true, encoding: .utf8)
            } else if !isDir.boolValue, let outPath = output {
                try result.output.write(to: URL(fileURLWithPath: outPath), atomically: true, encoding: .utf8)
            } else if !isDir.boolValue && !json {
                print(result.output)
            }
            let st = result.stats
            totals.origB += st.originalBytes
            totals.optB += st.optimizedBytes
            totals.origC += st.originalCommands
            totals.optC += st.optimizedCommands
            totals.origP += st.originalPoints
            totals.optP += st.optimizedPoints
            totals.paths += st.pathCount
        }

        let summary = SVGOptimizationStats(
            originalBytes: totals.origB,
            optimizedBytes: totals.optB,
            originalCommands: totals.origC,
            optimizedCommands: totals.optC,
            originalPoints: totals.origP,
            optimizedPoints: totals.optP,
            pathCount: totals.paths
        )
        emitReport(path: url.path, stats: summary)
    }

    private func collectSVGFiles(in dir: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        var urls: [URL] = []
        for case let fileURL as URL in enumerator where fileURL.pathExtension.lowercased() == "svg" {
            urls.append(fileURL)
        }
        return urls.sorted { $0.path < $1.path }
    }

    private func emitReport(path: String, stats: SVGOptimizationStats) {
        if json {
            var encoder = AemiJSON.JSONEncoder()
            encoder.options.prettyPrinted = true
            encoder.options.keyOrder = .sorted
            if let bytes = try? encoder.encodeToBytes(stats) {
                print(String(decoding: bytes, as: UTF8.self))
            }
            return
        }
        if inPlace || output != nil {
            let bytePct = String(format: "%.1f", stats.byteReductionRatio * 100)
            let ptPct = String(format: "%.1f", stats.pointReductionRatio * 100)
            let msg =
                "\(path): \(stats.originalBytes)B -> \(stats.optimizedBytes)B (-\(bytePct)%), "
                + "cmds \(stats.originalCommands) -> \(stats.optimizedCommands), "
                + "pts \(stats.originalPoints) -> \(stats.optimizedPoints) (-\(ptPct)%)"
            FileHandle.standardError.write(Data((msg + "\n").utf8))
        }
    }
}
