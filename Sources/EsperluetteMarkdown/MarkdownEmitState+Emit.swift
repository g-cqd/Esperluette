internal import AemiMath
internal import EsperluetteCore
internal import EsperluetteHTML
internal import Foundation

extension MarkdownEmitState {
    mutating func emitInlineMath() {
        inInlineMath = false
        let tex = inlineMathBuffer
        let display = inlineMathDisplay
        inlineMathBuffer = ""
        let cls = display ? "math-block" : "math-inline"
        if let mathml = MathMLRenderer.render(tex, display: display) {
            write { w in
                w.element("span", attributes: [("class", cls)]) { $0.appendRaw(mathml) }
            }
        } else {
            write { w in
                w.element("span", attributes: [("class", cls)]) { $0.appendEscapedText(tex) }
            }
        }
    }

    mutating func emitRawOrEscapedHTML(_ text: String, trailingNewline: Bool) {
        let allowRaw = allowRawHTML
        write {
            if allowRaw { $0.appendRaw(text) } else { $0.appendEscapedText(text) }
            if trailingNewline { $0.appendByte(UInt8(ascii: "\n")) }
        }
    }

    mutating func emitTextLeaf(_ text: String) {
        if inInlineMath {
            inlineMathBuffer.append(text)
            return
        }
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
        let safeHref = Self.isSafeLinkDestination(href) ? href : ""
        var attrs: [(String, String?)] = safeHref.isEmpty ? [] : [("href", safeHref)]
        if let title, !title.isEmpty { attrs.append(("title", title)) }
        if !safeHref.isEmpty && openExternalInNewTab && !siteHost.isEmpty
            && ExternalLinkPolicy.isExternal(href: safeHref, siteHost: siteHost)
        {
            attrs.append(("target", "_blank"))
            attrs.append(("rel", "noopener noreferrer"))
        }
        return attrs
    }

    /// Blocks unsafe URL schemes (`javascript:`, `vbscript:`, `data:`, etc.) and backslash protocol-relative
    /// smuggling (`/\`, `\\`) in Markdown link destinations (CWE-79).
    static func isSafeLinkDestination(_ raw: String) -> Bool {
        var cleaned = ""
        for scalar in raw.unicodeScalars {
            if scalar.value <= 0x20 || scalar.value == 0x7F { continue }
            cleaned.unicodeScalars.append(scalar)
        }
        guard !cleaned.isEmpty else { return false }
        if cleaned.hasPrefix("\\") || cleaned.hasPrefix("//") || cleaned.hasPrefix("/\\") {
            return false
        }
        if cleaned.hasPrefix("#") || cleaned.hasPrefix("/") {
            return true
        }
        for (idx, ch) in cleaned.enumerated() {
            if ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                return idx > 0
            }
            if ch == ":" {
                guard idx <= 64 else { return false }
                let scheme = String(cleaned.prefix(idx)).lowercased()
                return scheme == "http" || scheme == "https" || scheme == "mailto" || scheme == "tel"
            }
        }
        return true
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
        let langLower = lang.lowercased()
        let mathBlock = isMathBlock
        isMathBlock = false
        if mathBlock || langLower == "math" || langLower == "latex" || langLower == "tex",
            let mathml = MathMLRenderer.render(code, display: true)
        {
            write { w in
                w.element("div", attributes: [("class", "math-block")]) { $0.appendRaw(mathml) }
            }
            return
        }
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
