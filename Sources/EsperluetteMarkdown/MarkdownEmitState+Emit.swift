internal import EsperluetteCore
internal import EsperluetteHTML
internal import Foundation

extension MarkdownEmitState {
    mutating func emitTextLeaf(_ text: String) {
        if inImage {
            imageAlt.append(text)
            return
        }
        if inHeading { headingPlainText.append(text) }
        if inAutolink {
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

    func linkAttrs(href: String, title: String?) -> [(String, String?)] {
        var attrs: [(String, String?)] = [("href", href)]
        if let title, !title.isEmpty { attrs.append(("title", title)) }
        if openExternalInNewTab && !siteHost.isEmpty && ExternalLinkPolicy.isExternal(href: href, siteHost: siteHost) {
            attrs.append(("target", "_blank"))
            attrs.append(("rel", "noopener noreferrer"))
        }
        return attrs
    }

    mutating func openLink(href: String, title: String?) {
        let attrs = linkAttrs(href: href, title: title)
        write { $0.openTag("a", attributes: attrs) }
    }

    mutating func emitImage() {
        let dest = pendingLinkDest
        let alt = imageAlt
        let caption = pendingLinkTitle
        let root = assetsRoot
        let allowFigure = !inLink
        write { w in
            MarkdownMediaResolver.emitMedia(
                dest: dest,
                alt: alt,
                caption: caption,
                assetsRoot: root,
                allowFigure: allowFigure,
                into: &w
            )
        }
    }

    mutating func emitCodeBlock() {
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

    mutating func emitFootnoteRef(label: String) {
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

    mutating func beginTable() {
        tableSection = .none
        write {
            $0.openTag("div", attributes: [("class", "md-table")])
            $0.openTag("table")
        }
    }

    mutating func beginTableRow(isHeader: Bool) {
        inTableHeader = isHeader
        if isHeader {
            if tableSection != .head {
                write { $0.openTag("thead") }
                tableSection = .head
            }
        } else {
            if tableSection == .head { write { $0.closeTag("thead") } }
            if tableSection != .body {
                write { $0.openTag("tbody") }
                tableSection = .body
            }
        }
        write { $0.openTag("tr") }
    }

    mutating func finishTable() {
        if tableSection == .head {
            write { $0.closeTag("thead") }
        } else if tableSection == .body {
            write { $0.closeTag("tbody") }
        }
        tableSection = .none
        write {
            $0.closeTag("table")
            $0.closeTag("div")
        }
    }

    func alignAttr(_ payload: Int) -> [(String, String?)] {
        switch payload {
            case 1: [("class", "align-left")]
            case 2: [("class", "align-center")]
            case 3: [("class", "align-right")]
            default: []
        }
    }

    mutating func finishHeading() {
        let level = headingLevel
        let innerHTML = headingBuffer.string
        let title = headingPlainText.trimmingCharacters(in: .whitespacesAndNewlines)
        inHeading = false
        let tag = "h\(level)"
        if level >= 2, !title.isEmpty {
            let slug = uniqueHeadingID(for: title)
            headings.append(MarkdownHeading(level: level, title: title, id: slug))
            write { w in
                w.element(tag, attributes: [("id", slug)]) { $0.appendRaw(innerHTML) }
            }
        } else {
            write { w in
                w.element(tag) { $0.appendRaw(innerHTML) }
            }
        }
    }

    private mutating func uniqueHeadingID(for title: String) -> String {
        var base = ""
        var lastWasDash = false
        for ch in title.lowercased() {
            if ch.isASCII && (ch.isLetter || ch.isNumber) {
                base.append(ch)
                lastWasDash = false
            } else if !lastWasDash && !base.isEmpty {
                base.append("-")
                lastWasDash = true
            }
        }
        while base.hasSuffix("-") { base.removeLast() }
        if base.isEmpty { base = "section" }
        if usedHeadingIDs.insert(base).inserted { return base }
        var n = 2
        while !usedHeadingIDs.insert("\(base)-\(n)").inserted { n += 1 }
        return "\(base)-\(n)"
    }
}
