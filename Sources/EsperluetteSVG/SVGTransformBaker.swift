internal import AemiXML
internal import Foundation

/// Typed SVG XML DOM pass backed by `AemiXML.XMLTree` and `AemiXML.XMLSerializer`:
/// bakes safe affine `<g transform="translate(...) / scale(...) / matrix(...)">` wrappers directly
/// into child `<path d="..."/>` coordinates and eliminates redundant wrapper `<g>` elements.
enum SVGTransformBaker {
    struct Affine2D: Sendable, Equatable {
        var a: Double
        var b: Double
        var c: Double
        var d: Double
        var e: Double
        var f: Double

        func apply(_ p: SVGVec2) -> SVGVec2 {
            SVGVec2(x: a * p.x + c * p.y + e, y: b * p.x + d * p.y + f)
        }
    }

    /// Parses `svg` via `AemiXML.XMLTree`, bakes pure-translation `<g transform="translate(tx,ty)">`
    /// groups whose children are all `<path>` elements into the paths' `d` attributes, and returns
    /// the serialized XML only when at least one transform was baked and strictly saved bytes.
    static func bakeSafeGroupTransforms(in svg: String, precision: Int) -> String {
        guard svg.contains("<g"), svg.contains("transform=") else { return svg }
        guard let root = try? XMLTree(parsing: Array(svg.utf8)), root.name == "svg" else { return svg }

        var bakedCount = 0
        let transformed = rewriteNode(root, precision: precision, bakedCount: &bakedCount)
        guard bakedCount > 0 else { return svg }
        let emitted = XMLSerializer.serialize(transformed)
        return emitted.utf8.count < svg.utf8.count ? emitted : svg
    }

    private static func rewriteNode(_ node: XMLTree, precision: Int, bakedCount: inout Int) -> XMLTree {
        var newChildren: [XMLTree.Child] = []
        newChildren.reserveCapacity(node.children.count)

        for child in node.children {
            switch child {
                case .text:
                    newChildren.append(child)
                case .element(let elem):
                    let processed = rewriteNode(elem, precision: precision, bakedCount: &bakedCount)
                    if let unwrapped = tryBakeGroup(processed, precision: precision) {
                        bakedCount += 1
                        for sub in unwrapped { newChildren.append(.element(sub)) }
                    } else {
                        newChildren.append(.element(processed))
                    }
            }
        }
        return XMLTree(name: node.name, attributes: node.attributes, children: newChildren)
    }

    private static func tryBakeGroup(_ group: XMLTree, precision: Int) -> [XMLTree]? {
        guard group.name == "g", group.attributes.count == 1,
            group.attributes[0].name == "transform",
            let affine = parseTranslate(group.attributes[0].value)
        else {
            return nil
        }
        var bakedPaths: [XMLTree] = []
        for child in group.children {
            switch child {
                case .text(let s):
                    guard s.allSatisfy(\.isWhitespace) else { return nil }
                case .element(let el):
                    guard el.name == "path", el.children.isEmpty,
                        !el.attributes.contains(where: {
                            $0.name == "transform" || $0.name == "clip-path" || $0.name == "mask" || $0.name == "filter"
                        }),
                        let dIdx = el.attributes.firstIndex(where: { $0.name == "d" })
                    else {
                        return nil
                    }
                    let parsed = SVGPathParser.parse(el.attributes[dIdx].value)
                    guard !parsed.segments.isEmpty else { return nil }
                    let moved = applyAffine(affine, to: parsed.segments)
                    let newD = SVGPathEncoder.encode(moved, precision: precision)
                    var newAttrs = el.attributes
                    newAttrs[dIdx] = (name: "d", value: newD)
                    bakedPaths.append(XMLTree(name: "path", attributes: newAttrs, children: []))
            }
        }
        return bakedPaths.isEmpty ? nil : bakedPaths
    }

    /// Parses a pure SVG `translate(tx)` or `translate(tx, ty)` transform list (strictly preserving
    /// stroke widths, gradients, and arcs with zero distortion).
    static func parseTranslate(_ raw: String) -> Affine2D? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("translate("), trimmed.hasSuffix(")") else { return nil }
        let inner = trimmed.dropFirst("translate(".count).dropLast()
        // Reject chained transforms like `translate(1,2) rotate(45)`.
        guard !inner.contains("("), !inner.contains(")") else { return nil }
        let nums = inner.split { $0 == "," || $0.isWhitespace }.compactMap { Double($0) }
        guard nums.count == 1 || nums.count == 2 else { return nil }
        let tx = nums[0]
        let ty = nums.count == 2 ? nums[1] : 0.0
        return Affine2D(a: 1, b: 0, c: 0, d: 1, e: tx, f: ty)
    }

    private static func applyAffine(_ m: Affine2D, to segments: [SVGCanonSegment]) -> [SVGCanonSegment] {
        segments.map { seg in
            switch seg {
                case .moveTo(let p):
                    return .moveTo(m.apply(p))
                case .lineTo(let p):
                    return .lineTo(m.apply(p))
                case .cubicTo(let c):
                    return .cubicTo(.init(c1: m.apply(c.c1), c2: m.apply(c.c2), end: m.apply(c.end)))
                case .quadTo(let q):
                    return .quadTo(.init(c1: m.apply(q.c1), end: m.apply(q.end)))
                case .arcTo(let a):
                    // Pure translation preserves rx, ry, xAxisRotation, largeArc, and sweep identically.
                    return .arcTo(
                        .init(
                            rx: a.rx,
                            ry: a.ry,
                            rotation: a.rotation,
                            largeArc: a.largeArc,
                            sweep: a.sweep,
                            end: m.apply(a.end)
                        )
                    )
                case .closePath:
                    return .closePath
            }
        }
    }
}
