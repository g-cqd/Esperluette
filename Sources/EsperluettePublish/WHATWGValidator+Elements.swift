internal import AemiHTML

extension WHATWGValidator {
    static func checkDirectParent(
        node: HTMLDocument.Node,
        tag: String,
        in document: HTMLDocument,
        route: String,
        into findings: inout [AuditFinding]
    ) {
        let parent = document.parent(node)
        guard !parent.isNone, document.kind(parent) == .element else { return }
        let parentTag = String(decoding: document.name(parent), as: UTF8.self).lowercased()

        if parentTag == "ul" || parentTag == "ol", tag != "li", tag != "script", tag != "template" {
            findings.append(
                err(route, "whatwg.list-child", "<\(parentTag)> may not have direct <\(tag)> child (only <li>)")
            )
        }
        if parentTag == "dl", tag != "dt", tag != "dd", tag != "div", tag != "script", tag != "template" {
            findings.append(
                err(route, "whatwg.dl-child", "<dl> may not have direct <\(tag)> child (only <dt>, <dd>, or <div>)")
            )
        }
        if parentTag == "p", flowOnlyBlockTags.contains(tag) {
            findings.append(err(route, "whatwg.p-phrasing", "<p> may only contain phrasing content, found <\(tag)>"))
        }
    }

    static func checkAncestors(
        of node: HTMLDocument.Node,
        tag: String,
        in document: HTMLDocument,
        route: String,
        into findings: inout [AuditFinding]
    ) {
        var cursor = document.parent(node)
        while !cursor.isNone {
            if document.kind(cursor) == .element {
                let anc = String(decoding: document.name(cursor), as: UTF8.self).lowercased()
                if anc == "a" || anc == "button", interactiveTags.contains(tag) {
                    findings.append(
                        err(
                            route,
                            "whatwg.interactive-nesting",
                            "Interactive <\(tag)> cannot be nested inside <\(anc)>"
                        )
                    )
                    return
                }
                if anc == "header" || anc == "footer", tag == "header" || tag == "footer" {
                    findings.append(err(route, "whatwg.landmark-nesting", "<\(tag)> cannot be nested inside <\(anc)>"))
                    return
                }
                if anc == "p", flowOnlyBlockTags.contains(tag) {
                    findings.append(
                        err(route, "whatwg.p-phrasing", "<p> may only contain phrasing content, found nested <\(tag)>")
                    )
                    return
                }
            }
            cursor = document.parent(cursor)
        }
    }

    // swiftlint:disable:next function_parameter_count
    static func checkElementSpecific(
        node: HTMLDocument.Node,
        tag: String,
        attrs: [String: String],
        in document: HTMLDocument,
        route: String,
        into findings: inout [AuditFinding]
    ) {
        switch tag {
            case "img":
                if attrs["alt"] == nil {
                    findings.append(err(route, "w3c.img-alt", "<img> must have an alt attribute"))
                }
                if attrs["src"]?.isEmpty ?? true {
                    findings.append(err(route, "w3c.img-src", "<img> must have a non-empty src attribute"))
                }
            case "label":
                var count = 0
                for desc in document.descendants(of: node) where document.kind(desc) == .element {
                    if labelableTags.contains(String(decoding: document.name(desc), as: UTF8.self).lowercased()) {
                        count += 1
                    }
                }
                if count > 1 {
                    findings.append(
                        err(
                            route,
                            "whatwg.label-descendants",
                            "<label> contains \(count) labelable descendants (maximum 1)"
                        )
                    )
                }
            case "figure":
                let captions = elementChildren(of: node, in: document)
                    .filter {
                        String(decoding: document.name($0), as: UTF8.self).lowercased() == "figcaption"
                    }
                    .count
                if captions > 1 {
                    findings.append(
                        err(route, "w3c.multiple-figcaption", "<figure> may contain at most one <figcaption>")
                    )
                }
            case "picture":
                var sawImg = false
                for child in elementChildren(of: node, in: document) {
                    let cTag = String(decoding: document.name(child), as: UTF8.self).lowercased()
                    if cTag == "img" {
                        sawImg = true
                    } else if cTag == "source", sawImg {
                        findings.append(
                            err(route, "w3c.picture-order", "<source> must appear before <img> inside <picture>")
                        )
                    }
                }
                if !sawImg {
                    findings.append(err(route, "w3c.picture-img", "<picture> must contain an <img> fallback element"))
                }
            case "time":
                if let dt = attrs["datetime"], !isValidW3CDateTime(dt) {
                    findings.append(
                        err(
                            route,
                            "w3c.invalid-datetime",
                            "<time datetime=\"\(dt)\"> is not a valid W3C date/time value"
                        )
                    )
                }
            default:
                break
        }
    }

    private static func elementChildren(of node: HTMLDocument.Node, in document: HTMLDocument) -> [HTMLDocument.Node] {
        var out: [HTMLDocument.Node] = []
        var cursor = document.firstChild(node)
        while !cursor.isNone {
            if document.kind(cursor) == .element { out.append(cursor) }
            cursor = document.nextSibling(cursor)
        }
        return out
    }

    private static func isValidW3CDateTime(_ raw: String) -> Bool {
        let b = Array(raw.utf8)
        let d: (UInt8) -> Bool = { $0 >= 48 && $0 <= 57 }
        guard b.count >= 4, b.prefix(4).allSatisfy(d) else { return false }
        if b.count == 4 { return true }
        guard b[4] == 45 else { return false }
        if b.count == 7 { return d(b[5]) && d(b[6]) }
        return b.count >= 10 && d(b[5]) && d(b[6]) && b[7] == 45 && d(b[8]) && d(b[9])
    }
}
