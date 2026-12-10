internal import AemiDigest
internal import AemiIO
internal import Dispatch
internal import Foundation
internal import Synchronization

extension OpenGraphGenerator {
    private struct PendingCard: Sendable {
        let index: Int
        let outputPath: String
        let svg: String
        let cachePath: String?
    }

    /// Generates and rasterizes every card in `specs` to `1200x630` PNG using `rsvg-convert`.
    /// When `cacheDirectory` is provided, identical SVGs reuse cached PNGs via SHA-256 content
    /// hashing and cache misses rasterize concurrently across CPU cores.
    public static func generate(
        _ specs: [OpenGraphCardSpec],
        cacheDirectory: String? = nil
    ) throws(OpenGraphError) {
        guard !specs.isEmpty else { return }
        let fm = FileManager.default
        if let cacheDirectory {
            try createDirectory(cacheDirectory, using: fm)
        }
        let pending = try preparePendingCards(specs, cacheDirectory: cacheDirectory, using: fm)
        guard !pending.isEmpty else { return }
        try rasterizeBatch(pending, using: fm)
    }

    private static func createDirectory(_ path: String, using fm: FileManager) throws(OpenGraphError) {
        do {
            try fm.createDirectory(atPath: path, withIntermediateDirectories: true)
        } catch {
            throw .ioFailed(error.localizedDescription)
        }
    }

    private static func preparePendingCards(
        _ specs: [OpenGraphCardSpec],
        cacheDirectory: String?,
        using fm: FileManager
    ) throws(OpenGraphError) -> [PendingCard] {
        var pending: [PendingCard] = []
        for (index, spec) in specs.enumerated() {
            let svg = renderSVG(spec)
            let outURL = URL(fileURLWithPath: spec.outputPath)
            let cachePath = cacheDirectory.map { "\($0)/\(sha256Hex(svg)).png" }
            do {
                try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let cachePath, fm.fileExists(atPath: cachePath) {
                    let cached = try Data(contentsOf: URL(fileURLWithPath: cachePath))
                    try AtomicFile.replace(at: outURL.path, with: Array(cached))
                    continue
                }
            } catch {
                throw .ioFailed(error.localizedDescription)
            }
            pending.append(PendingCard(index: index, outputPath: spec.outputPath, svg: svg, cachePath: cachePath))
        }
        return pending
    }

    private static func rasterizeBatch(_ work: [PendingCard], using fm: FileManager) throws(OpenGraphError) {
        guard let tool = OpenGraphPrimitives.findRsvgConvert() else { throw .rasterizerNotFound }
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("esperluette-og-\(UUID().uuidString)")
        try createDirectory(tmpDir.path, using: fm)
        defer { try? fm.removeItem(at: tmpDir) }

        let firstError = Mutex<OpenGraphError?>(nil)
        DispatchQueue.concurrentPerform(iterations: work.count) { idx in
            if firstError.withLock({ $0 != nil }) { return }
            let item = work[idx]
            let svgURL = tmpDir.appendingPathComponent("card-\(item.index).svg")
            do {
                try AtomicFile.replace(at: svgURL.path, with: Array(item.svg.utf8))
                try OpenGraphPrimitives.rasterize(tool: tool, svgPath: svgURL.path, pngPath: item.outputPath)
                if let cachePath = item.cachePath {
                    let bytes = try Data(contentsOf: URL(fileURLWithPath: item.outputPath))
                    try AtomicFile.replace(at: cachePath, with: Array(bytes))
                }
            } catch let err as OpenGraphError {
                firstError.withLock { if $0 == nil { $0 = err } }
            } catch {
                firstError.withLock { if $0 == nil { $0 = .ioFailed(error.localizedDescription) } }
            }
        }
        if let err = firstError.withLock({ $0 }) { throw err }
    }

    private static func sha256Hex(_ text: String) -> String {
        ContentDigest.sha256(Array(text.utf8))
            .map { byte in
                let s = String(byte, radix: 16)
                return s.count == 1 ? "0\(s)" : s
            }
            .joined()
    }
}
