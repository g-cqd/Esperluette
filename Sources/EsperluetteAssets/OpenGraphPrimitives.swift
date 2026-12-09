internal import AemiKernel
internal import EsperluetteHTML
internal import Foundation

/// Typed SVG primitives, text wrapping, and rasterizer helpers for ``OpenGraphGenerator``.
enum OpenGraphPrimitives {
    /// Fritsch–Carlson monotone cubic Hermite spline area path in pixel coordinates.
    static func activityAreaPath(
        values: [Int],
        x0: Double,
        yBottom: Double,
        width: Double,
        height: Double,
        padTop: Double = 6
    ) -> String? {
        guard let firstNonZero = values.firstIndex(where: { $0 > 0 }) else { return nil }
        let start = max(0, firstNonZero - 2)
        let slice = Array(values[start...])
        guard slice.count >= 2, let rawMax = slice.max(), rawMax > 0 else { return nil }

        let n = slice.count
        let vmax = Double(rawMax)
        let usableH = height - padTop
        let xs = (0 ..< n).map { x0 + (Double($0) / Double(n - 1)) * width }
        let ys = slice.map { yBottom - (Double($0) / vmax) * usableH }

        let dx = (0 ..< n - 1).map { xs[$0 + 1] - xs[$0] }
        let secant = (0 ..< n - 1).map { (ys[$0 + 1] - ys[$0]) / dx[$0] }

        var slopes = Array(repeating: 0.0, count: n)
        slopes[0] = secant[0]
        slopes[n - 1] = secant[n - 2]
        for i in 1 ..< n - 1 {
            slopes[i] = secant[i - 1] * secant[i] <= 0 ? 0 : 0.5 * (secant[i - 1] + secant[i])
        }

        for i in 0 ..< n - 1 {
            if abs(secant[i]) < 1e-9 {
                slopes[i] = 0
                slopes[i + 1] = 0
            } else {
                let a = slopes[i] / secant[i]
                let b = slopes[i + 1] / secant[i]
                let s = a * a + b * b
                if s > 9 {
                    let tau = 3.0 / s.squareRoot()
                    slopes[i] = tau * a * secant[i]
                    slopes[i + 1] = tau * b * secant[i]
                }
            }
        }

        var parts = ["M\(fmt(x0)),\(fmt(yBottom))", "L\(fmt(xs[0])),\(fmt(ys[0]))"]
        for i in 0 ..< n - 1 {
            let h = dx[i]
            let c1x = xs[i] + h / 3
            let c1y = ys[i] + slopes[i] * h / 3
            let c2x = xs[i + 1] - h / 3
            let c2y = ys[i + 1] - slopes[i + 1] * h / 3
            parts.append("C\(fmt(c1x)),\(fmt(c1y)) \(fmt(c2x)),\(fmt(c2y)) \(fmt(xs[i + 1])),\(fmt(ys[i + 1]))")
        }
        parts.append("L\(fmt(xs[n - 1])),\(fmt(yBottom)) Z")
        return parts.joined(separator: " ")
    }

    /// Renders an app icon clipped to an iOS squircle radius with a hairline stroke so bright icons
    /// stand out cleanly against warm-paper `#fbfbf9` backgrounds.
    static func borderedAppIcon(
        id: String,
        x: Double,
        y: Double,
        size: Double,
        href: String
    ) -> SVGNode {
        let radius = (size * 0.225).rounded()
        let inset = 0.75
        let strokeRect = SVGNode.Entry.element(
            tag: "rect",
            attributes: [
                ("x", fmt(x + inset)),
                ("y", fmt(y + inset)),
                ("width", fmt(size - inset * 2)),
                ("height", fmt(size - inset * 2)),
                ("rx", fmt(radius - inset)),
                ("fill", "none"),
                ("stroke", "#141413"),
                ("stroke-opacity", "0.14"),
                ("stroke-width", "1.5")
            ],
            children: []
        )
        return SVGNode(
            SVGNode.defs {
                SVGNode.clipPath(id: id) {
                    SVGNode.rect(x: x, y: y, width: size, height: size, rx: radius)
                }
            }
            .entries
                + SVGNode.g(clipPath: "url(#\(id))") {
                    SVGNode.image(x: x, y: y, width: size, height: size, href: href)
                }
                .entries
                + [strokeRect]
        )
    }

    /// Renders a soft top-to-bottom monochrome gradient activity wave.
    static func activityWave(path: String) -> SVGNode {
        let stopTop = SVGNode.Entry.element(
            tag: "stop",
            attributes: [("offset", "0%"), ("stop-color", "#141413"), ("stop-opacity", "0.10")],
            children: []
        )
        let stopBottom = SVGNode.Entry.element(
            tag: "stop",
            attributes: [("offset", "100%"), ("stop-color", "#141413"), ("stop-opacity", "0.01")],
            children: []
        )
        let grad = SVGNode.Entry.element(
            tag: "linearGradient",
            attributes: [("id", "og-wave"), ("x1", "0"), ("y1", "0"), ("x2", "0"), ("y2", "1")],
            children: [stopTop, stopBottom]
        )
        let defs = SVGNode.Entry.element(tag: "defs", attributes: [], children: [grad])
        let wave = SVGNode.Entry.element(
            tag: "path",
            attributes: [("d", path), ("fill", "url(#og-wave)")],
            children: []
        )
        return SVGNode([defs, wave])
    }

    static func loadDataURI(at path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty else { return nil }
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        let mime = ext == "png" ? "image/png" : (ext == "jpg" || ext == "jpeg" ? "image/jpeg" : "image/webp")
        let encoded = String(decoding: Base64.encode(Array(data)), as: UTF8.self)
        return "data:\(mime);base64,\(encoded)"
    }

    static func wrapText(_ text: String, maxChars: Int, maxLines: Int) -> [String] {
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

    static func findRsvgConvert() -> String? {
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

    static func rasterize(tool: String, svgPath: String, pngPath: String) throws(OpenGraphError) {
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

    private static func fmt(_ v: Double) -> String {
        let rounded = (v * 10).rounded() / 10
        if rounded == rounded.rounded() { return "\(Int(rounded))" }
        return "\(rounded)"
    }
}
