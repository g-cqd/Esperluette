internal import AemiIO
internal import AemiKernel
internal import EsperluetteHTML
internal import Foundation

/// Dynamically renders Swiss editorial `1200x630` OpenGraph cards via the typed ``SVGNode`` DSL
/// and rasterizes them to PNG via `rsvg-convert` on both macOS and Linux.
public enum OpenGraphGenerator {
    private static let displayFont = "SF Pro Display, Inter, Helvetica Neue, Arial, sans-serif"
    private static let bodyFont = "SF Pro Text, Inter, Helvetica Neue, Arial, sans-serif"

    /// Generates a deterministic `1200x630` SVG document for `spec` using ``SVGNode``.
    public static func renderSVG(_ spec: OpenGraphCardSpec) -> String {
        let hasIcon = spec.iconPath != nil
        let textX: Double = hasIcon ? 268 : 72
        let titleLines = wrapText(spec.title, maxChars: hasIcon ? 24 : 32, maxLines: 3)
        let subtitleLines = wrapText(spec.subtitle, maxChars: hasIcon ? 50 : 66, maxLines: 2)
        let titleSize: Double = titleLines.count >= 3 ? 52 : (titleLines.count == 2 ? 60 : 68)
        let iconHref = spec.iconPath.flatMap(loadDataURI)

        let doc = SVGNode.svg(
            viewBox: SVGViewBox(width: 1200, height: 630),
            width: 1200,
            height: 630,
            xmlns: true
        ) {
            SVGNode.rect(width: 1200, height: 630, fill: "#fbfbfa")
            SVGNode.rect(x: 72, y: 72, width: 1056, height: 1, fill: "#e5e4df")
            renderWordmark(spec.brand)
            SVGNode.text(
                x: 1128,
                y: 124,
                fontFamily: bodyFont,
                fontSize: 22,
                fill: "#6b6b6b",
                textAnchor: "end",
                spec.brand.host
            )
            if let iconHref {
                SVGNode.image(x: 72, y: 210, width: 156, height: 156, href: iconHref)
            }
            renderBodyLines(
                textX: textX,
                hasIcon: hasIcon,
                eyebrow: spec.eyebrow,
                titleLines: titleLines,
                titleSize: titleSize,
                subtitleLines: subtitleLines
            )
            SVGNode.rect(x: 72, y: 528, width: 1056, height: 1, fill: "#e5e4df")
            SVGNode.text(x: 72, y: 572, fontFamily: bodyFont, fontSize: 22, fill: "#6b6b6b", spec.footer)
            if !spec.accentSegments.isEmpty {
                renderAccentCapsule(spec.accentSegments)
            }
        }
        return doc.renderString()
    }

    /// Generates and rasterizes every card in `specs` to `1200x630` PNG using `rsvg-convert`.
    public static func generate(_ specs: [OpenGraphCardSpec]) throws(OpenGraphError) {
        guard !specs.isEmpty else { return }
        guard let tool = findRsvgConvert() else { throw .rasterizerNotFound }
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("esperluette-og-\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        } catch {
            throw .ioFailed(error.localizedDescription)
        }
        defer { try? fm.removeItem(at: tmpDir) }

        for (index, spec) in specs.enumerated() {
            let svg = renderSVG(spec)
            let svgURL = tmpDir.appendingPathComponent("card-\(index).svg")
            let outURL = URL(fileURLWithPath: spec.outputPath)
            do {
                try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try AtomicFile.replace(at: svgURL.path, with: Array(svg.utf8))
            } catch {
                throw .ioFailed(error.localizedDescription)
            }
            try rasterize(tool: tool, svgPath: svgURL.path, pngPath: outURL.path)
        }
    }

    private static func renderWordmark(_ brand: OpenGraphBrand) -> SVGNode {
        if let light = brand.light {
            return .text(
                x: 72,
                y: 128,
                fontFamily: displayFont,
                fontSize: 34,
                fill: "#141414",
                letterSpacing: "-1.2"
            ) {
                SVGNode.tspan(fontWeight: "700", brand.bold)
                SVGNode.tspan(fontWeight: "200", light)
            }
        }
        return .text(
            x: 72,
            y: 126,
            fontFamily: displayFont,
            fontSize: 26,
            fill: "#141414",
            fontWeight: "500",
            letterSpacing: "-0.4",
            brand.bold
        )
    }

    private static func renderBodyLines(
        textX: Double,
        hasIcon: Bool,
        eyebrow: String?,
        titleLines: [String],
        titleSize: Double,
        subtitleLines: [String]
    ) -> SVGNode {
        var entries: [SVGNode.Entry] = []
        var cursorY: Double = hasIcon ? 250 : (eyebrow == nil ? 255 : 235)
        if let eyebrow {
            entries.append(
                contentsOf:
                    SVGNode.text(x: textX, y: cursorY, fontFamily: bodyFont, fontSize: 22, fill: "#6b6b6b", eyebrow)
                    .entries
            )
            cursorY += 56
        } else if hasIcon {
            cursorY = 278
        }
        for line in titleLines {
            entries.append(
                contentsOf:
                    SVGNode.text(
                        x: textX,
                        y: cursorY,
                        fontFamily: displayFont,
                        fontSize: titleSize,
                        fill: "#141414",
                        fontWeight: "600",
                        letterSpacing: "-1.6",
                        line
                    )
                    .entries
            )
            cursorY += titleSize + 12
        }
        cursorY += 8
        for line in subtitleLines {
            entries.append(
                contentsOf:
                    SVGNode.text(x: textX, y: cursorY, fontFamily: bodyFont, fontSize: 28, fill: "#6b6b6b", line)
                    .entries
            )
            cursorY += 38
        }
        return SVGNode(entries)
    }

    private static func renderAccentCapsule(_ segments: [OpenGraphAccentSegment]) -> SVGNode {
        let total = max(0.0001, segments.reduce(0.0) { $0 + max(0, $1.share) })
        let gap = 4.0
        let usable = max(10.0, 1056.0 - gap * Double(max(0, segments.count - 1)))
        var cursor = 72.0
        var rectEntries: [SVGNode.Entry] = []
        for (idx, seg) in segments.enumerated() {
            let width = max(2.0, ((max(0, seg.share) / total) * usable).rounded())
            rectEntries.append(
                contentsOf: SVGNode.rect(x: cursor.rounded(), y: 602, width: width, height: 6, fill: seg.color).entries
            )
            cursor += width + (idx + 1 < segments.count ? gap : 0)
        }
        return SVGNode(
            SVGNode.defs {
                SVGNode.clipPath(id: "cap") {
                    SVGNode.rect(x: 72, y: 602, width: 1056, height: 6, rx: 3)
                }
            }
            .entries
                + SVGNode.g(clipPath: "url(#cap)") {
                    SVGNode(rectEntries)
                }
                .entries
        )
    }

    private static func loadDataURI(at path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty else { return nil }
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        let mime = ext == "png" ? "image/png" : (ext == "jpg" || ext == "jpeg" ? "image/jpeg" : "image/webp")
        let encoded = String(decoding: Base64.encode(Array(data)), as: UTF8.self)
        return "data:\(mime);base64,\(encoded)"
    }

    private static func wrapText(_ text: String, maxChars: Int, maxLines: Int) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        var lines: [String] = []
        var current = ""
        for word in words {
            if current.isEmpty {
                current = word
            } else if current.count + 1 + word.count <= maxChars {
                current += " " + word
            } else {
                lines.append(current)
                current = word
                if lines.count == maxLines { break }
            }
        }
        if !current.isEmpty, lines.count < maxLines { lines.append(current) }
        if lines.count == maxLines {
            let joinedCount = lines.joined(separator: " ").count
            if joinedCount < text.count, let last = lines.last, !last.hasSuffix("…") {
                lines[lines.count - 1] = String(last.prefix(max(1, maxChars - 1))) + "…"
            }
        }
        return lines
    }

    private static func findRsvgConvert() -> String? {
        let candidates = ["/opt/homebrew/bin/rsvg-convert", "/usr/local/bin/rsvg-convert", "/usr/bin/rsvg-convert"]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) { return path }
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for dir in envPath.split(separator: ":") {
                let candidate = "\(dir)/rsvg-convert"
                if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
            }
        }
        return nil
    }

    private static func rasterize(tool: String, svgPath: String, pngPath: String) throws(OpenGraphError) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: tool)
        proc.arguments = ["-w", "1200", "-h", "630", "-f", "png", "-o", pngPath, svgPath]
        let errPipe = Pipe()
        proc.standardError = errPipe
        do {
            try proc.run()
        } catch {
            throw .ioFailed(error.localizedDescription)
        }
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            throw .rasterizeFailed(
                outputPath: pngPath,
                exitCode: proc.terminationStatus,
                stderr: String(decoding: errData, as: UTF8.self)
            )
        }
    }
}
