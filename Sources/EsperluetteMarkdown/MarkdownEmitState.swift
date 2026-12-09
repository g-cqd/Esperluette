internal import AemiMarkdown
internal import EsperluetteHTML

struct MarkdownEmitState {
    let doc: MarkdownDocument
    let abbreviations: [String: String]
    let siteHost: String
    let openExternalInNewTab: Bool

    var body = HTMLWriter(capacity: 8192)
    var frontMatterLines: [String] = []
    var frontMatterText: String?

    var inFrontMatter = false
    var inCodeBlock = false
    var codeInfo = ""
    var codeLines: [String] = []
    var inHTMLBlock = false

    var inFootnoteDef = false
    var currentFootnoteLabel = ""
    var footnoteBuffer = HTMLWriter(capacity: 256)
    var footnoteDefs: [String: String] = [:]
    var footnoteOrder: [String] = []

    var pendingLinkDest = ""
    var pendingLinkTitle: String?
    var inLink = false
    var inImage = false
    var imageAlt = ""
    var inAutolink = false
    var autolinkPayload = 0
    var inCodeSpan = false
    var inTableHeader = false
    var listOrderedStack: [Bool] = []
    var pendingVirtualSpaces = 0

    mutating func run() {
        for event in doc.events {
            switch event {
                case .enter(let node): handleEnter(node)
                case .exit(let node): handleExit(node)
                case .leaf(let node): handleLeaf(node)
            }
        }
    }

    mutating func finish() -> String {
        if !footnoteOrder.isEmpty {
            body.element("section", attributes: [("class", "article-notes"), ("aria-labelledby", "notes-heading")]) {
                sec in
                sec.element("h2", attributes: [("id", "notes-heading")]) { $0.appendEscapedText("Notes") }
                sec.element("ol") { ol in
                    for (idx, label) in footnoteOrder.enumerated() {
                        let num = idx + 1
                        let content = footnoteDefs[label] ?? ""
                        ol.element("li", attributes: [("id", "fn-\(num)")]) { li in
                            li.appendRaw(content)
                            li.element(
                                "a",
                                attributes: [
                                    ("class", "fn-back"), ("href", "#fnref-\(num)"),
                                    ("aria-label", "Back to reference \(num)")
                                ]
                            ) { $0.appendRaw("&#8617;") }
                        }
                    }
                }
            }
        }
        return body.string
    }

    private mutating func write(_ op: (inout HTMLWriter) -> Void) {
        if inFootnoteDef { op(&footnoteBuffer) } else { op(&body) }
    }

    private func slice(_ range: Range<Int>) -> String {
        guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= doc.source.count else { return "" }
        return String(decoding: doc.source[range], as: UTF8.self)
    }

    private mutating func handleEnter(_ node: MarkdownNode) {
        switch node.kind {
            case .frontMatter:
                inFrontMatter = true
                frontMatterLines.removeAll()
            case .footnoteDefinition:
                inFootnoteDef = true
                currentFootnoteLabel = ""
                footnoteBuffer = HTMLWriter(capacity: 256)
            case .codeBlock:
                inCodeBlock = true
                codeInfo = ""
                codeLines.removeAll()
            case .htmlBlock: inHTMLBlock = true
            case .paragraph: write { $0.openTag("p") }
            case .heading: write { $0.openTag("h\(min(max(node.payload, 1), 6))") }
            case .blockQuote: write { $0.openTag("blockquote") }
            case .list:
                let ordered = ListFlags(rawValue: node.payload).contains(.ordered)
                listOrderedStack.append(ordered)
                write { $0.openTag(ordered ? "ol" : "ul") }
            case .listItem: write { $0.openTag("li") }
            case .table: write { $0.openTag("table") }
            case .tableRow:
                inTableHeader = node.payload == 1
                write { $0.openTag("tr") }
            case .tableCell:
                let cellTag = inTableHeader ? "th" : "td"
                let attrs = alignAttr(node.payload)
                write { $0.openTag(cellTag, attributes: attrs) }
            case .emphasis: write { $0.openTag("em") }
            case .strong: write { $0.openTag("strong") }
            case .strikethrough: write { $0.openTag("del") }
            case .codeSpan:
                inCodeSpan = true
                write { $0.openTag("code") }
            case .math:
                write { $0.openTag("span", attributes: [("class", node.payload == 1 ? "math-block" : "math-inline")]) }
            case .link:
                inLink = true
                pendingLinkDest = ""
                pendingLinkTitle = nil
            case .image:
                inImage = true
                pendingLinkDest = ""
                pendingLinkTitle = nil
                imageAlt = ""
            case .autolink:
                inAutolink = true
                autolinkPayload = node.payload
            default: break
        }
    }

    private mutating func handleExit(_ node: MarkdownNode) {
        switch node.kind {
            case .frontMatter:
                inFrontMatter = false
                frontMatterText = frontMatterLines.joined(separator: "\n")
            case .footnoteDefinition:
                footnoteDefs[currentFootnoteLabel] = footnoteBuffer.string
                inFootnoteDef = false
            case .codeBlock:
                emitCodeBlock()
                inCodeBlock = false
            case .htmlBlock: inHTMLBlock = false
            case .paragraph: write { $0.closeTag("p") }
            case .heading: write { $0.closeTag("h\(min(max(node.payload, 1), 6))") }
            case .blockQuote: write { $0.closeTag("blockquote") }
            case .list:
                let ordered = listOrderedStack.popLast() ?? false
                write { $0.closeTag(ordered ? "ol" : "ul") }
            case .listItem: write { $0.closeTag("li") }
            case .table: write { $0.closeTag("table") }
            case .tableRow:
                inTableHeader = false
                write { $0.closeTag("tr") }
            case .tableCell:
                let cellTag = inTableHeader ? "th" : "td"
                write { $0.closeTag(cellTag) }
            case .emphasis: write { $0.closeTag("em") }
            case .strong: write { $0.closeTag("strong") }
            case .strikethrough: write { $0.closeTag("del") }
            case .codeSpan:
                inCodeSpan = false
                write { $0.closeTag("code") }
            case .math: write { $0.closeTag("span") }
            case .link:
                inLink = false
                write { $0.closeTag("a") }
            case .image:
                emitImage()
                inImage = false
            case .autolink: inAutolink = false
            default: break
        }
    }

    private mutating func handleLeaf(_ node: MarkdownNode) {
        switch node.kind {
            case .footnoteLabel: currentFootnoteLabel = slice(node.range)
            case .infoString: codeInfo = slice(node.range)
            case .virtualSpaces: pendingVirtualSpaces = node.value
            case .codeLine:
                let prefix = pendingVirtualSpaces > 0 ? String(repeating: " ", count: pendingVirtualSpaces) : ""
                pendingVirtualSpaces = 0
                let line = prefix + slice(node.range)
                if inFrontMatter {
                    frontMatterLines.append(line)
                } else if inCodeBlock {
                    codeLines.append(line)
                } else if inHTMLBlock {
                    write {
                        $0.appendRaw(line)
                        $0.appendByte(UInt8(ascii: "\n"))
                    }
                }
            case .thematicBreak: write { $0.element("hr") }
            case .linkDestination:
                pendingLinkDest = String(decoding: doc.decode(node.range), as: UTF8.self)
                if inLink { openLink(href: pendingLinkDest, title: pendingLinkTitle) }
            case .linkTitle: pendingLinkTitle = String(decoding: doc.decode(node.range), as: UTF8.self)
            case .footnoteReference: emitFootnoteRef(label: slice(node.range))
            case .text: emitTextLeaf(slice(node.range))
            case .entity:
                let decoded = String(decoding: doc.decode(node.range), as: UTF8.self)
                if inImage { imageAlt.append(decoded) } else { write { $0.appendEscapedText(decoded) } }
            case .htmlInline:
                let raw = slice(node.range)
                write { $0.appendRaw(raw) }
            case .taskMarker:
                var attrs: [(String, String?)] = [("type", "checkbox"), ("disabled", nil)]
                if node.payload == 1 { attrs.append(("checked", nil)) }
                write { $0.element("input", attributes: attrs) }
            case .softBreak:
                let ch: UInt8 = inCodeSpan ? UInt8(ascii: " ") : UInt8(ascii: "\n")
                write { $0.appendByte(ch) }
            case .hardBreak: write { $0.element("br") }
            default: break
        }
    }

    private mutating func emitTextLeaf(_ text: String) {
        if inImage {
            imageAlt.append(text)
        } else if inAutolink {
            let href = autolinkPayload == 1 ? "mailto:\(text)" : (text.hasPrefix("www.") ? "https://\(text)" : text)
            let attrs = linkAttrs(href: href, title: nil)
            write { $0.element("a", attributes: attrs) { $0.appendEscapedText(text) } }
        } else if inCodeSpan || abbreviations.isEmpty {
            write { $0.appendEscapedText(text) }
        } else {
            let map = abbreviations
            write { MarkdownHTMLRenderer.writeWithAbbreviations(text, abbreviations: map, into: &$0) }
        }
    }

    private func linkAttrs(href: String, title: String?) -> [(String, String?)] {
        var attrs: [(String, String?)] = [("href", href)]
        if let title, !title.isEmpty { attrs.append(("title", title)) }
        if openExternalInNewTab && !siteHost.isEmpty && Link<Text>.isExternal(href: href, siteHost: siteHost) {
            attrs.append(("target", "_blank"))
            attrs.append(("rel", "noopener noreferrer"))
        }
        return attrs
    }

    private mutating func openLink(href: String, title: String?) {
        let attrs = linkAttrs(href: href, title: title)
        write { $0.openTag("a", attributes: attrs) }
    }

    private mutating func emitImage() {
        var attrs: [(String, String?)] = [("src", pendingLinkDest), ("alt", imageAlt), ("loading", "lazy")]
        if let title = pendingLinkTitle, !title.isEmpty { attrs.append(("title", title)) }
        write { $0.element("img", attributes: attrs) }
    }

    private mutating func emitCodeBlock() {
        let code = codeLines.joined(separator: "\n")
        let info = codeInfo
        let lang = info.split(separator: " ").first.map(String.init) ?? ""
        write { w in
            w.element("div", attributes: [("class", "code-block")]) { block in
                if !lang.isEmpty {
                    block.element("span", attributes: [("class", "code-lang")]) { $0.appendEscapedText(lang) }
                }
                block.element("pre") { pre in
                    let attrs: [(String, String?)] = lang.isEmpty ? [] : [("class", "lang-\(lang)")]
                    pre.element("code", attributes: attrs) {
                        CodeHighlighter.highlight(code, infoString: info, into: &$0)
                    }
                }
            }
        }
    }

    private mutating func emitFootnoteRef(label: String) {
        let num =
            footnoteOrder.firstIndex(of: label).map { $0 + 1 }
            ?? {
                footnoteOrder.append(label)
                return footnoteOrder.count
            }()
        write { w in
            w.element("sup", attributes: [("class", "fn-ref"), ("id", "fnref-\(num)")]) { sup in
                sup.element("a", attributes: [("href", "#fn-\(num)"), ("aria-label", "Footnote \(num)")]) {
                    $0.appendEscapedText("\(num)")
                }
            }
        }
    }

    private func alignAttr(_ payload: Int) -> [(String, String?)] {
        switch payload {
            case 1: [("style", "text-align:left")]
            case 2: [("style", "text-align:center")]
            case 3: [("style", "text-align:right")]
            default: []
        }
    }
}
