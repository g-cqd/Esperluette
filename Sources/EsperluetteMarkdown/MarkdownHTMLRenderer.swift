internal import AemiMarkdown
internal import EsperluetteHTML

/// Rendered Markdown artifact: HTML5, raw front-matter text (if present), extracted headings
/// (for Table of Contents), estimated reading time, and bidirectional footnote count.
public struct RenderedMarkdown: Sendable, Hashable {
    public let html: String
    public let frontMatter: String?
    public let headings: [MarkdownHeading]
    public let readingMinutes: Int
    public let footnoteCount: Int

    public init(
        html: String,
        frontMatter: String?,
        headings: [MarkdownHeading] = [],
        readingMinutes: Int,
        footnoteCount: Int
    ) {
        self.html = html
        self.frontMatter = frontMatter
        self.headings = headings
        self.readingMinutes = readingMinutes
        self.footnoteCount = footnoteCount
    }
}

/// Converts CommonMark + GFM (tables, strikethrough, autolinks, task lists, footnotes, alerts,
/// math, front matter) into semantic HTML5 via `AemiMarkdown`, `AemiLexers`, and ``HTMLWriter``.
public enum MarkdownHTMLRenderer {
    public static func render(
        _ source: String,
        siteHost: String = "",
        openExternalInNewTab: Bool = true,
        assetsRoot: String? = nil,
        allowRawHTML: Bool = false
    ) -> RenderedMarkdown {
        let (cleaned, abbreviations) = extractAbbreviations(from: source)
        let bytes = Array(cleaned.utf8)
        let extensions: MarkdownExtensions = [
            .tables, .strikethrough, .autolinks, .taskLists, .footnotes, .alerts, .math, .frontMatter
        ]
        let doc = MarkdownParser.parse(bytes, extensions: extensions)
        var state = MarkdownEmitState(
            doc: doc,
            abbreviations: abbreviations,
            siteHost: siteHost,
            openExternalInNewTab: openExternalInNewTab,
            assetsRoot: assetsRoot,
            allowRawHTML: allowRawHTML
        )
        state.run()
        let words = countWords(in: cleaned)
        let minutes = max(1, (words + 110) / 220)
        return RenderedMarkdown(
            html: state.finish(),
            frontMatter: state.frontMatterText,
            headings: state.headings,
            readingMinutes: minutes,
            footnoteCount: state.footnoteOrder.count
        )
    }

    static func writeWithAbbreviations(
        _ text: String,
        abbreviations: [String: String],
        into writer: inout HTMLWriter
    ) {
        var cursor = text.startIndex
        while cursor < text.endIndex {
            var matched: (key: String, end: String.Index)?
            for (abbr, _) in abbreviations where text[cursor...].hasPrefix(abbr) {
                let end = text.index(cursor, offsetBy: abbr.count)
                let beforeOK = cursor == text.startIndex || !isWordChar(text[text.index(before: cursor)])
                let afterOK = end == text.endIndex || !isWordChar(text[end])
                if beforeOK && afterOK && (matched == nil || abbr.count > (matched?.key.count ?? 0)) {
                    matched = (abbr, end)
                }
            }
            if let hit = matched, let title = abbreviations[hit.key] {
                writer.element("abbr", attributes: [("title", title)]) { $0.appendEscapedText(hit.key) }
                cursor = hit.end
            } else {
                let next = text.index(after: cursor)
                writer.appendEscapedText(String(text[cursor]))
                cursor = next
            }
        }
    }

    private static func isWordChar(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber || ch == "_"
    }

    /// Strips kramdown `*[ABBR]: Title` definitions before Markdown parsing and returns the map.
    private static func extractAbbreviations(from source: String) -> (String, [String: String]) {
        var abbrs: [String: String] = [:]
        var kept: [Substring] = []
        for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("*["), let close = line.firstIndex(of: "]") {
                let after = line.index(after: close)
                if after < line.endIndex, line[after] == ":" {
                    let key = String(line[line.index(line.startIndex, offsetBy: 2) ..< close])
                    let val = line[line.index(after: after)...].drop(while: { $0 == " " || $0 == "\t" })
                    if !key.isEmpty && !val.isEmpty {
                        abbrs[key] = String(val)
                        continue
                    }
                }
            }
            kept.append(line)
        }
        return (kept.joined(separator: "\n"), abbrs)
    }

    private static func countWords(in text: String) -> Int {
        var count = 0
        var inWord = false
        for b in text.utf8 {
            let isAlnum = (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b >= 0x80
            if isAlnum && !inWord {
                count += 1
                inWord = true
            } else if !isAlnum {
                inWord = false
            }
        }
        return count
    }
}
