internal import Foundation

extension SVGOptimizer {
    /// Optimizes a standalone `<svg>...</svg>` document: all `<path d="...">` attributes plus
    /// optional `<rect>`, `<line>`, `<polygon>`, `<polyline>` shape-to-path conversions when
    /// shorter and safe, using a single viewBox-derived precision across the document.
    public static func optimizeDocument(
        _ svg: String,
        options: SVGOptimizeOptions = SVGOptimizeOptions()
    ) -> SVGOptimizationResult {
        let origBytes = svg.utf8.count
        let refSize = extractViewBoxMaxDim(from: svg)
        let hasStylesheet = svg.contains("<style")
        var working = svg
        var totalOrigCmds = 0
        var totalOptCmds = 0
        var totalOrigPts = 0
        var totalOptPts = 0
        var pathCount = 0

        if options.convertShapesToPaths && !hasStylesheet {
            working = convertBasicShapes(in: working, options: options, referenceSize: refSize)
        }

        working = rewriteTags(in: working, prefix: "<path", suffix: ">") { tag in
            replaceDAttribute(in: tag) { dAttr in
                var localOpts = options
                if tag.contains("marker-mid") { localOpts.preserveVertices = true }
                let res = optimizePath(dAttr, options: localOpts, referenceSize: refSize)
                totalOrigCmds += res.stats.originalCommands
                totalOptCmds += res.stats.optimizedCommands
                totalOrigPts += res.stats.originalPoints
                totalOptPts += res.stats.optimizedPoints
                pathCount += 1
                return res.output
            } ?? tag
        }

        let finalSVG = working.utf8.count <= origBytes ? working : svg
        return SVGOptimizationResult(
            output: finalSVG,
            stats: SVGOptimizationStats(
                originalBytes: origBytes,
                optimizedBytes: finalSVG.utf8.count,
                originalCommands: totalOrigCmds,
                optimizedCommands: totalOptCmds,
                originalPoints: totalOrigPts,
                optimizedPoints: totalOptPts,
                pathCount: pathCount
            )
        )
    }

    /// Optimizes every inline `<svg ...>...</svg>` block inside a rendered HTML string.
    public static func optimizeInlineSVGs(
        in html: String,
        options: SVGOptimizeOptions = SVGOptimizeOptions()
    ) -> String {
        rewriteTags(in: html, prefix: "<svg", suffix: "</svg>") { block in
            let afterPrefix = block.index(block.startIndex, offsetBy: 4)
            if afterPrefix < block.endIndex {
                let ch = block[afterPrefix]
                if ch != " " && ch != ">" && ch != "\n" && ch != "\t" { return block }
            }
            return optimizeDocument(block, options: options).output
        }
    }

    private static func rewriteTags(
        in text: String,
        prefix: String,
        suffix: String,
        transform: (String) -> String
    ) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        var cursor = text.startIndex
        while let start = text.range(of: prefix, range: cursor ..< text.endIndex) {
            guard let end = text.range(of: suffix, range: start.upperBound ..< text.endIndex) else { break }
            out += text[cursor ..< start.lowerBound]
            out += transform(String(text[start.lowerBound ..< end.upperBound]))
            cursor = end.upperBound
        }
        out += text[cursor...]
        return out
    }

    private static func parseDoubleList(_ text: String) -> [Double] {
        text.split { $0 == " " || $0 == "," || $0 == "\t" || $0 == "\n" }.compactMap(Double.init)
    }

    private static func extractViewBoxMaxDim(from svg: String) -> Double? {
        guard let attr = extractAttr("viewBox", from: svg) else { return nil }
        let nums = parseDoubleList(attr)
        guard nums.count == 4, nums[2] > 0, nums[3] > 0 else { return nil }
        return max(nums[2], nums[3])
    }

    private static func replaceDAttribute(in tag: String, transform: (String) -> String) -> String? {
        for quote in ["\"", "'"] {
            let needle = " d=\(quote)"
            if let keyRange = tag.range(of: needle),
                let valEnd = tag.range(of: quote, range: keyRange.upperBound ..< tag.endIndex)
            {
                let origD = String(tag[keyRange.upperBound ..< valEnd.lowerBound])
                return String(tag[..<keyRange.upperBound]) + transform(origD) + String(tag[valEnd.lowerBound...])
            }
        }
        return nil
    }

    private static func convertBasicShapes(
        in svg: String,
        options: SVGOptimizeOptions,
        referenceSize: Double?
    ) -> String {
        var result = svg
        for tagName in ["polygon", "polyline", "line", "rect"] {
            result = rewriteTags(in: result, prefix: "<\(tagName) ", suffix: "/>") { tag in
                guard !tag.contains("id="), let d = shapeTagToPathD(tagName: tagName, tag: tag) else { return tag }
                let optD = optimizePath(d, options: options, referenceSize: referenceSize).output
                guard !optD.isEmpty else { return tag }
                let preserved = stripGeometryAttributes(from: tag, tagName: tagName)
                let candidate = "<path d=\"\(optD)\"\(preserved)/>"
                return candidate.utf8.count < tag.utf8.count ? candidate : tag
            }
        }
        return result
    }

    private static func shapeTagToPathD(tagName: String, tag: String) -> String? {
        switch tagName {
            case "line":
                guard let x1 = numAttr("x1", tag), let y1 = numAttr("y1", tag),
                    let x2 = numAttr("x2", tag), let y2 = numAttr("y2", tag)
                else { return nil }
                return "M\(x1) \(y1)L\(x2) \(y2)"
            case "rect":
                guard let w = numAttr("width", tag), let h = numAttr("height", tag), w > 0, h > 0,
                    extractAttr("rx", from: tag) == nil, extractAttr("ry", from: tag) == nil
                else { return nil }
                let x = numAttr("x", tag) ?? 0
                let y = numAttr("y", tag) ?? 0
                return "M\(x) \(y)H\(x + w)V\(y + h)H\(x)Z"
            case "polygon", "polyline":
                guard let ptsStr = extractAttr("points", from: tag) else { return nil }
                let nums = parseDoubleList(ptsStr)
                guard nums.count >= 4 else { return nil }
                var d = "M\(nums[0]) \(nums[1])"
                for idx in 1 ..< (nums.count / 2) { d += "L\(nums[idx * 2]) \(nums[idx * 2 + 1])" }
                return tagName == "polygon" ? d + "Z" : d
            default:
                return nil
        }
    }

    private static func stripGeometryAttributes(from tag: String, tagName: String) -> String {
        let drop: Set<String> = ["x", "y", "x1", "y1", "x2", "y2", "width", "height", "points"]
        let body = tag.dropFirst(tagName.count + 1).dropLast(2)
        var kept = ""
        var idx = body.startIndex
        while idx < body.endIndex {
            while idx < body.endIndex && body[idx].isWhitespace { idx = body.index(after: idx) }
            guard idx < body.endIndex else { break }
            let nameStart = idx
            while idx < body.endIndex && body[idx] != "=" && !body[idx].isWhitespace { idx = body.index(after: idx) }
            let name = String(body[nameStart ..< idx])
            guard idx < body.endIndex && body[idx] == "=" else { break }
            idx = body.index(after: idx)
            guard idx < body.endIndex else { break }
            let q = body[idx]
            idx = body.index(after: idx)
            let valStart = idx
            while idx < body.endIndex && body[idx] != q { idx = body.index(after: idx) }
            let val = String(body[valStart ..< idx])
            if idx < body.endIndex { idx = body.index(after: idx) }
            if !drop.contains(name) { kept += " \(name)=\"\(val)\"" }
        }
        return kept
    }

    private static func extractAttr(_ name: String, from tag: String) -> String? {
        for q in ["\"", "'"] {
            if let s = tag.range(of: " \(name)=\(q)"),
                let e = tag.range(of: q, range: s.upperBound ..< tag.endIndex)
            {
                return String(tag[s.upperBound ..< e.lowerBound])
            }
        }
        return nil
    }

    private static func numAttr(_ name: String, _ tag: String) -> Double? {
        guard let raw = extractAttr(name, from: tag), !raw.contains("%"), !raw.hasSuffix("em") else { return nil }
        return Double(raw)
    }
}
