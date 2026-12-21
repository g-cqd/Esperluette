internal import AemiMarkdown
internal import AemiMath
internal import EsperluetteHTML

struct MarkdownEmitState {
    let doc: MarkdownDocument
    let abbreviations: [String: String]
    let siteHost: String
    let openExternalInNewTab: Bool
    let assetsRoot: String?
    let allowRawHTML: Bool

    var body = HTMLWriter(capacity: 8192)
    var frontMatterLines: [String] = []
    var frontMatterText: String?

    var inFrontMatter = false
    var inCodeBlock = false
    var isMathBlock = false
    var codeInfo = ""
    var codeLines: [String] = []
    var inHTMLBlock = false
    var inInlineMath = false
    var inlineMathDisplay = false
    var inlineMathBuffer = ""

    var inFootnoteDef = false
    var currentFootnoteLabel = ""
    var footnoteBuffer = HTMLWriter(capacity: 256)
    var footnoteDefs: [String: String] = [:]
    var footnoteOrder: [String] = []

    var inHeading = false
    var headingLevel = 0
    var headingBuffer = HTMLWriter(capacity: 128)
    var headingPlainText = ""
    var usedHeadingIDs: Set<String> = []
    var headings: [MarkdownHeading] = []

    var pendingLinkDest = ""
    var pendingLinkTitle: String?
    var inLink = false
    var inImage = false
    var imageAlt = ""
    var inAutolink = false
    var autolinkPayload = 0
    var inCodeSpan = false
    var inTableHeader = false
    var tableSection: TableSection = .none
    var listOrderedStack: [Bool] = []
    var pendingVirtualSpaces = 0

    enum TableSection {
        case none
        case head
        case body
    }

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
                            ) { $0.element("span", attributes: [("aria-hidden", "true")]) { $0.appendRaw("&#8617;") } }
                        }
                    }
                }
            }
        }
        return unwrapFigureParagraphs(body.string)
    }

    private func unwrapFigureParagraphs(_ html: String) -> String {
        let openPat = #"<p><figure class="article-fig">"#
        let closePat = "</figure></p>"
        guard html.contains(openPat) else { return html }
        var result = html
        while let openRange = result.firstRange(of: openPat),
            let closeRange = result[openRange.upperBound...].firstRange(of: closePat)
        {
            let inner = result[openRange.upperBound ..< closeRange.lowerBound]
            guard !inner.contains("</p>") else {
                break
            }
            let replacement = #"<figure class="article-fig">\#(inner)</figure>"#
            result.replaceSubrange(openRange.lowerBound ..< closeRange.upperBound, with: replacement)
        }
        return result
    }

    mutating func write(_ op: (inout HTMLWriter) -> Void) {
        if inHeading {
            op(&headingBuffer)
        } else if inFootnoteDef {
            op(&footnoteBuffer)
        } else {
            op(&body)
        }
    }

    private func slice(_ range: Range<Int>) -> String {
        guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= doc.source.count else { return "" }
        return String(decoding: doc.source[range], as: UTF8.self)
    }

    private func simpleTag(for kind: NodeKind, payload: Int) -> String? {
        switch kind {
            case .paragraph: "p"
            case .blockQuote: "blockquote"
            case .listItem: "li"
            case .emphasis: "em"
            case .strong: "strong"
            case .strikethrough: "del"
            default: nil
        }
    }

    private mutating func handleEnter(_ node: MarkdownNode) {
        if node.kind == .heading {
            inHeading = true
            headingLevel = min(max(node.payload, 1), 6)
            headingBuffer = HTMLWriter(capacity: 128)
            headingPlainText = ""
            return
        }
        if let tag = simpleTag(for: node.kind, payload: node.payload) {
            write { $0.openTag(tag) }
            return
        }
        switch node.kind {
            case .frontMatter: beginFrontMatter()
            case .footnoteDefinition: beginFootnoteDef()
            case .codeBlock: beginCodeBlock(isMath: node.payload == 2)
            case .htmlBlock: inHTMLBlock = true
            case .list:
                let ordered = ListFlags(rawValue: node.payload).contains(.ordered)
                listOrderedStack.append(ordered)
                write { $0.openTag(ordered ? "ol" : "ul") }
            case .table: beginTable()
            case .tableRow: beginTableRow(isHeader: node.payload == 1)
            case .tableCell:
                let tag = inTableHeader ? "th" : "td"
                var attrs = alignAttr(node.payload)
                if inTableHeader { attrs.append(("scope", "col")) }
                write { $0.openTag(tag, attributes: attrs) }
            case .codeSpan:
                inCodeSpan = true
                write { $0.openTag("code") }
            case .math:
                inInlineMath = true
                inlineMathDisplay = node.payload == 1
                inlineMathBuffer = ""
            case .link:
                inLink = true
                resetLinkState()
            case .image:
                inImage = true
                resetLinkState()
                imageAlt = ""
            case .autolink:
                inAutolink = true
                autolinkPayload = node.payload
            default: break
        }
    }

    private mutating func beginFrontMatter() {
        inFrontMatter = true
        frontMatterLines.removeAll()
    }

    private mutating func beginFootnoteDef() {
        inFootnoteDef = true
        currentFootnoteLabel = ""
        footnoteBuffer = HTMLWriter(capacity: 256)
    }

    private mutating func beginCodeBlock(isMath: Bool) {
        inCodeBlock = true
        isMathBlock = isMath
        codeInfo = ""
        codeLines.removeAll()
    }

    private mutating func resetLinkState() {
        pendingLinkDest = ""
        pendingLinkTitle = nil
    }

    private mutating func handleExit(_ node: MarkdownNode) {
        if node.kind == .heading {
            finishHeading()
            return
        }
        if let tag = simpleTag(for: node.kind, payload: node.payload) {
            write { $0.closeTag(tag) }
            return
        }
        finishStructuredBlock(node.kind)
    }

    private mutating func finishStructuredBlock(_ kind: NodeKind) {
        switch kind {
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
            case .list:
                let listTag = (listOrderedStack.popLast() ?? false) ? "ol" : "ul"
                write { $0.closeTag(listTag) }
            case .table: finishTable()
            case .tableRow:
                inTableHeader = false
                write { $0.closeTag("tr") }
            case .tableCell:
                let closeCell = inTableHeader ? "th" : "td"
                write { $0.closeTag(closeCell) }
            case .codeSpan:
                inCodeSpan = false
                write { $0.closeTag("code") }
            case .math:
                emitInlineMath()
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
            case .codeLine: emitCodeLine(slice(node.range))
            case .linkDestination, .linkTitle, .footnoteReference, .text, .entity:
                handleInlineContentLeaf(node)
            case .thematicBreak, .htmlInline, .taskMarker, .softBreak, .hardBreak:
                handleFormattingLeaf(node)
            default: break
        }
    }

    private mutating func emitCodeLine(_ text: String) {
        let prefix = pendingVirtualSpaces > 0 ? String(repeating: " ", count: pendingVirtualSpaces) : ""
        pendingVirtualSpaces = 0
        let line = prefix + text
        if inFrontMatter {
            frontMatterLines.append(line)
        } else if inCodeBlock {
            codeLines.append(line)
        } else if inHTMLBlock {
            emitRawOrEscapedHTML(line, trailingNewline: true)
        }
    }

    private mutating func handleInlineContentLeaf(_ node: MarkdownNode) {
        switch node.kind {
            case .linkDestination:
                pendingLinkDest = String(decoding: doc.decode(node.range), as: UTF8.self)
                if inLink && !inImage { openLink(href: pendingLinkDest, title: pendingLinkTitle) }
            case .linkTitle:
                pendingLinkTitle = String(decoding: doc.decode(node.range), as: UTF8.self)
            case .footnoteReference:
                emitFootnoteRef(label: slice(node.range))
            case .text:
                emitTextLeaf(slice(node.range))
            case .entity:
                let decoded = String(decoding: doc.decode(node.range), as: UTF8.self)
                if inImage {
                    imageAlt.append(decoded)
                } else {
                    if inHeading { headingPlainText.append(decoded) }
                    write { $0.appendEscapedText(decoded) }
                }
            default: break
        }
    }

    private mutating func handleFormattingLeaf(_ node: MarkdownNode) {
        switch node.kind {
            case .thematicBreak: write { $0.element("hr") }
            case .htmlInline: emitRawOrEscapedHTML(slice(node.range), trailingNewline: false)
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
}
