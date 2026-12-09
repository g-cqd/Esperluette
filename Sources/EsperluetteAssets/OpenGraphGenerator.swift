internal import AemiIO
internal import EsperluetteHTML
internal import Foundation

/// Dynamically renders Swiss editorial `1200x630` OpenGraph cards typeset strictly in
/// **Inter Display** and **Inter**, rasterized to PNG via `rsvg-convert` on macOS and Linux.
public enum OpenGraphGenerator {
    private static let displayFont = "Inter Display, Inter, sans-serif"
    private static let bodyFont = "Inter, sans-serif"

    /// Generates a deterministic `1200x630` SVG document for `spec` using ``SVGNode``.
    public static func renderSVG(_ spec: OpenGraphCardSpec) -> String {
        let hasIcon = spec.iconPath != nil
        let hasCapsule = !spec.accentSegments.isEmpty
        let textX: Double = hasIcon ? 268 : 72
        let titleLines = OpenGraphPrimitives.wrapText(spec.title, maxChars: hasIcon ? 24 : 26, maxLines: 3)
        let subtitleLines = OpenGraphPrimitives.wrapText(spec.subtitle, maxChars: hasIcon ? 48 : 64, maxLines: 2)
        let titleSize: Double = titleLines.count >= 3 ? 48 : (titleLines.count == 2 ? 58 : 64)
        let iconHref = spec.iconPath.flatMap(OpenGraphPrimitives.loadDataURI)
        let wavePath = OpenGraphPrimitives.activityAreaPath(
            values: spec.activitySeries,
            x0: 72,
            yBottom: 546,
            width: 1056,
            height: 96
        )

        let doc = SVGNode.svg(
            viewBox: SVGViewBox(width: 1200, height: 630),
            width: 1200,
            height: 630,
            xmlns: true
        ) {
            SVGNode.rect(width: 1200, height: 630, fill: "#fbfbf9")
            if !spec.brandHeroMode {
                renderWordmark(spec.brand)
                SVGNode.rect(x: 72, y: 116, width: 1056, height: 1, fill: "#e6e5e1")
            }
            SVGNode.text(
                x: 1128,
                y: 92,
                fontFamily: bodyFont,
                fontSize: 20,
                fill: "#5c5b57",
                textAnchor: "end",
                spec.brand.host
            )

            if spec.brandHeroMode {
                renderBrandHero(spec)
            } else {
                if let iconHref {
                    OpenGraphPrimitives.borderedAppIcon(id: "og-icon", x: 72, y: 232, size: 156, href: iconHref)
                }
                renderBodyLines(
                    textX: textX,
                    hasIcon: hasIcon,
                    eyebrow: spec.eyebrow,
                    titleLines: titleLines,
                    titleSize: titleSize,
                    subtitleLines: subtitleLines
                )
            }

            if let wavePath {
                OpenGraphPrimitives.activityWave(path: wavePath)
            }
            renderFooter(spec, hasCapsule: hasCapsule)
            if hasCapsule {
                renderAccentCapsule(spec.accentSegments)
            }
        }
        return doc.renderString()
    }

    /// Generates and rasterizes every card in `specs` to `1200x630` PNG using `rsvg-convert`.
    public static func generate(_ specs: [OpenGraphCardSpec]) throws(OpenGraphError) {
        guard !specs.isEmpty else { return }
        guard let tool = OpenGraphPrimitives.findRsvgConvert() else { throw .rasterizerNotFound }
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
            try OpenGraphPrimitives.rasterize(tool: tool, svgPath: svgURL.path, pngPath: outURL.path)
        }
    }

    private static func renderWordmark(_ brand: OpenGraphBrand) -> SVGNode {
        if let light = brand.light {
            return .text(
                x: 72,
                y: 92,
                fontFamily: displayFont,
                fontSize: 26,
                fill: "#141413",
                letterSpacing: "-1.0"
            ) {
                SVGNode.tspan(fontWeight: "700", brand.bold)
                SVGNode.tspan(fontWeight: "200", light)
            }
        }
        return .text(
            x: 72,
            y: 92,
            fontFamily: displayFont,
            fontSize: 24,
            fill: "#141413",
            fontWeight: "500",
            letterSpacing: "-0.4",
            brand.bold
        )
    }

    private static func renderBrandHero(_ spec: OpenGraphCardSpec) -> SVGNode {
        var entries: [SVGNode.Entry] = []
        let heroWordmark: SVGNode =
            if let light = spec.brand.light {
                .text(
                    x: 72,
                    y: 268,
                    fontFamily: displayFont,
                    fontSize: 92,
                    fill: "#141413",
                    letterSpacing: "-3.6"
                ) {
                    SVGNode.tspan(fontWeight: "700", spec.brand.bold)
                    SVGNode.tspan(fontWeight: "200", light)
                }
            } else {
                .text(
                    x: 72,
                    y: 268,
                    fontFamily: displayFont,
                    fontSize: 80,
                    fill: "#141413",
                    fontWeight: "600",
                    letterSpacing: "-2.4",
                    spec.title
                )
            }
        entries.append(contentsOf: heroWordmark.entries)
        entries.append(
            contentsOf:
                SVGNode.text(x: 72, y: 318, fontFamily: bodyFont, fontSize: 28, fill: "#5c5b57", spec.subtitle).entries
        )
        for (idx, path) in spec.showcaseIcons.enumerated() {
            guard let href = OpenGraphPrimitives.loadDataURI(at: path) else { continue }
            let iconNode = OpenGraphPrimitives.borderedAppIcon(
                id: "og-show-\(idx)",
                x: 72 + Double(idx) * 104,
                y: 368,
                size: 84,
                href: href
            )
            entries.append(contentsOf: iconNode.entries)
        }
        return SVGNode(entries)
    }

    // swiftlint:disable:next function_parameter_count
    private static func renderBodyLines(
        textX: Double,
        hasIcon: Bool,
        eyebrow: String?,
        titleLines: [String],
        titleSize: Double,
        subtitleLines: [String]
    ) -> SVGNode {
        var entries: [SVGNode.Entry] = []
        // Inter Display cap height ≈ 0.73em; a tight 1.04 title leading keeps wrapped titles compact.
        let capHeight = titleSize * 0.73
        let titleStep = (titleSize * 1.04).rounded()
        let eyebrowGap: Double = eyebrow != nil ? 56.0 : 0
        let subtitleGap = 50.0
        let subtitleStep = 34.0
        let totalBlockHeight =
            eyebrowGap + capHeight + Double(max(0, titleLines.count - 1)) * titleStep
            + (subtitleLines.isEmpty ? 0 : subtitleGap + Double(subtitleLines.count - 1) * subtitleStep)
        let centerY: Double = hasIcon ? 310 : 300
        let blockTop = max(150.0, centerY - totalBlockHeight / 2)
        var cursorY = blockTop + eyebrowGap + capHeight

        if let eyebrow {
            // 32px of air between the eyebrow baseline and the title cap line.
            let eyebrowY = cursorY - capHeight - 32
            entries.append(
                contentsOf:
                    SVGNode.text(
                        x: textX,
                        y: eyebrowY,
                        fontFamily: bodyFont,
                        fontSize: 20,
                        fill: "#5c5b57",
                        eyebrow
                    )
                    .entries
            )
        }
        for line in titleLines {
            entries.append(
                contentsOf:
                    SVGNode.text(
                        x: textX,
                        y: cursorY,
                        fontFamily: displayFont,
                        fontSize: titleSize,
                        fill: "#141413",
                        fontWeight: "600",
                        letterSpacing: "-1.8",
                        line
                    )
                    .entries
            )
            cursorY += titleStep
        }
        // `cursorY` is one step below the last title baseline; rewind to it, then add the subtitle gap.
        cursorY = cursorY - titleStep + subtitleGap
        for line in subtitleLines {
            entries.append(
                contentsOf:
                    SVGNode.text(x: textX, y: cursorY, fontFamily: bodyFont, fontSize: 26, fill: "#5c5b57", line)
                    .entries
            )
            cursorY += subtitleStep
        }
        return SVGNode(entries)
    }

    private static func renderFooter(_ spec: OpenGraphCardSpec, hasCapsule: Bool) -> SVGNode {
        var entries: [SVGNode.Entry] = []
        let footerY: Double = hasCapsule ? 534 : 562
        if !hasCapsule {
            entries.append(contentsOf: SVGNode.rect(x: 72, y: 520, width: 1056, height: 1, fill: "#e6e5e1").entries)
        }
        entries.append(
            contentsOf:
                SVGNode.text(x: 72, y: footerY, fontFamily: bodyFont, fontSize: 20, fill: "#5c5b57", spec.footer)
                .entries
        )
        if let trailing = spec.footerTrailing, !trailing.isEmpty {
            entries.append(
                contentsOf:
                    SVGNode.text(
                        x: 1128,
                        y: footerY,
                        fontFamily: bodyFont,
                        fontSize: 20,
                        fill: "#5c5b57",
                        textAnchor: "end",
                        trailing
                    )
                    .entries
            )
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
                contentsOf: SVGNode.rect(x: cursor.rounded(), y: 558, width: width, height: 8, fill: seg.color).entries
            )
            cursor += width + (idx + 1 < segments.count ? gap : 0)
        }
        return SVGNode(
            SVGNode.defs {
                SVGNode.clipPath(id: "cap") {
                    SVGNode.rect(x: 72, y: 558, width: 1056, height: 8, rx: 4)
                }
            }
            .entries
                + SVGNode.g(clipPath: "url(#cap)") { SVGNode(rectEntries) }.entries
        )
    }
}
