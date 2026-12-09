internal import AemiIO
internal import AemiKernel
internal import EsperluetteHTML
internal import Foundation

/// Weighted color slice rendered as a rounded capsule bar inside an OpenGraph card.
public struct OpenGraphAccentSegment: Sendable, Hashable {
    public let color: String
    public let share: Double

    public init(color: String, share: Double) {
        self.color = color
        self.share = share
    }
}

/// Masthead branding rendered at the top of an OpenGraph card.
public struct OpenGraphBrand: Sendable, Hashable {
    public let bold: String
    public let light: String?
    public let host: String

    public init(bold: String, light: String? = nil, host: String) {
        self.bold = bold
        self.light = light
        self.host = host
    }
}

/// Declarative specification for a dynamically generated `1200x630` OpenGraph card.
public struct OpenGraphCardSpec: Sendable, Hashable {
    public let outputPath: String
    public let brand: OpenGraphBrand
    public let eyebrow: String?
    public let title: String
    public let subtitle: String
    public let footer: String
    public let iconPath: String?
    public let accentSegments: [OpenGraphAccentSegment]

    public init(
        outputPath: String,
        brand: OpenGraphBrand,
        eyebrow: String? = nil,
        title: String,
        subtitle: String,
        footer: String,
        iconPath: String? = nil,
        accentSegments: [OpenGraphAccentSegment] = []
    ) {
        self.outputPath = outputPath
        self.brand = brand
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.footer = footer
        self.iconPath = iconPath
        self.accentSegments = accentSegments
    }
}

/// Errors thrown by ``OpenGraphGenerator``.
public enum OpenGraphError: Error, Sendable, Equatable {
    case rasterizerNotFound
    case rasterizeFailed(outputPath: String, exitCode: Int32, stderr: String)
    case ioFailed(String)
}

/// Dynamically renders Swiss editorial `1200x630` OpenGraph SVG cards and rasterizes them to PNG
/// via `rsvg-convert` on both macOS and Linux.
public enum OpenGraphGenerator {
    private static let displayFont = "SF Pro Display, Inter, Helvetica Neue, Arial, sans-serif"
    private static let bodyFont = "SF Pro Text, Inter, Helvetica Neue, Arial, sans-serif"

    /// Generates a deterministic `1200x630` SVG document for `spec`.
    public static func renderSVG(_ spec: OpenGraphCardSpec) -> String {
        let hasIcon = spec.iconPath != nil
        let textX = hasIcon ? 268 : 72
        let titleLines = wrapText(spec.title, maxChars: hasIcon ? 24 : 32, maxLines: 3)
        let subtitleLines = wrapText(spec.subtitle, maxChars: hasIcon ? 50 : 66, maxLines: 2)
        let titleSize = titleLines.count >= 3 ? 52 : (titleLines.count == 2 ? 60 : 68)

        var parts: [String] = [
            #"<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">"#,
            ##"<rect width="1200" height="630" fill="#fbfbfa"/>"##,
            ##"<rect x="72" y="72" width="1056" height="1" fill="#e5e4df"/>"##,
            renderWordmark(spec.brand),
            svgText(x: 1128, y: 124, size: 22, fill: "#6b6b6b", anchor: "end", content: spec.brand.host)
        ]
        if let iconPath = spec.iconPath, let iconTag = renderIcon(at: iconPath) {
            parts.append(iconTag)
        }

        var cursorY = hasIcon ? 250 : (spec.eyebrow == nil ? 255 : 235)
        if let eyebrow = spec.eyebrow {
            parts.append(svgText(x: textX, y: cursorY, size: 22, fill: "#6b6b6b", content: eyebrow))
            cursorY += 56
        } else if hasIcon {
            cursorY = 278
        }

        for line in titleLines {
            parts.append(
                svgText(
                    x: textX,
                    y: cursorY,
                    size: titleSize,
                    fill: "#141414",
                    font: displayFont,
                    weight: "600",
                    tracking: "-1.6",
                    content: line
                )
            )
            cursorY += titleSize + 12
        }

        cursorY += 8
        for line in subtitleLines {
            parts.append(svgText(x: textX, y: cursorY, size: 28, fill: "#6b6b6b", content: line))
            cursorY += 38
        }

        parts.append(##"<rect x="72" y="528" width="1056" height="1" fill="#e5e4df"/>"##)
        parts.append(svgText(x: 72, y: 572, size: 22, fill: "#6b6b6b", content: spec.footer))
        if !spec.accentSegments.isEmpty {
            parts.append(renderAccentCapsule(spec.accentSegments))
        }
        parts.append("</svg>")
        return parts.joined(separator: "\n")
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

    // swiftlint:disable:next function_parameter_count
    private static func svgText(
        x: Int,
        y: Int,
        size: Int,
        fill: String,
        font: String = bodyFont,
        weight: String? = nil,
        tracking: String? = nil,
        anchor: String? = nil,
        content: String
    ) -> String {
        var writer = HTMLWriter(capacity: 192)
        var attrs: [(String, String?)] = [
            ("x", "\(x)"),
            ("y", "\(y)"),
            ("font-family", font),
            ("font-size", "\(size)"),
            ("fill", fill)
        ]
        if let weight { attrs.append(("font-weight", weight)) }
        if let tracking { attrs.append(("letter-spacing", tracking)) }
        if let anchor { attrs.append(("text-anchor", anchor)) }
        writer.element("text", attributes: attrs) { $0.appendEscapedText(content) }
        return writer.string
    }

    private static func renderWordmark(_ brand: OpenGraphBrand) -> String {
        var writer = HTMLWriter(capacity: 224)
        if let light = brand.light {
            writer.element(
                "text",
                attributes: [
                    ("x", "72"), ("y", "128"), ("font-family", displayFont),
                    ("font-size", "34"), ("fill", "#141414"), ("letter-spacing", "-1.2")
                ]
            ) { text in
                text.element("tspan", attributes: [("font-weight", "700")]) { $0.appendEscapedText(brand.bold) }
                text.element("tspan", attributes: [("font-weight", "200")]) { $0.appendEscapedText(light) }
            }
            return writer.string
        }
        return svgText(
            x: 72,
            y: 126,
            size: 26,
            fill: "#141414",
            font: displayFont,
            weight: "500",
            tracking: "-0.4",
            content: brand.bold
        )
    }

    private static func renderIcon(at path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty else { return nil }
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        let mime = ext == "png" ? "image/png" : (ext == "jpg" || ext == "jpeg" ? "image/jpeg" : "image/webp")
        let encoded = String(decoding: Base64.encode(Array(data)), as: UTF8.self)
        return #"<image x="72" y="210" width="156" height="156" href="data:\#(mime);base64,\#(encoded)"/>"#
    }

    private static func renderAccentCapsule(_ segments: [OpenGraphAccentSegment]) -> String {
        let total = max(0.0001, segments.reduce(0.0) { $0 + max(0, $1.share) })
        let barW = 1056.0
        let gap = 4.0
        let usable = max(10.0, barW - gap * Double(max(0, segments.count - 1)))
        var cursor = 72.0
        var writer = HTMLWriter(capacity: 384)
        writer.appendRaw(
            #"<defs><clipPath id="cap"><rect x="72" y="602" width="1056" height="6" rx="3"/></clipPath></defs><g clip-path="url(#cap)">"#
        )
        for (idx, seg) in segments.enumerated() {
            let width = (max(0, seg.share) / total) * usable
            writer.element(
                "rect",
                attributes: [
                    ("x", "\(Int(cursor.rounded()))"),
                    ("y", "602"),
                    ("width", "\(max(2, Int(width.rounded())))"),
                    ("height", "6"),
                    ("fill", seg.color)
                ]
            )
            cursor += width + (idx + 1 < segments.count ? gap : 0)
        }
        writer.appendRaw("</g>")
        return writer.string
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
        if !current.isEmpty, lines.count < maxLines {
            lines.append(current)
        }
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
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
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
            let msg = String(decoding: errData, as: UTF8.self)
            throw .rasterizeFailed(outputPath: pngPath, exitCode: proc.terminationStatus, stderr: msg)
        }
    }
}
