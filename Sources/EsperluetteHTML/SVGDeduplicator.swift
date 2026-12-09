internal import AemiDigest
internal import Foundation

/// Deduplicates repeated inline `<svg>` elements within a rendered HTML page by hoisting
/// identical `(viewBox, innerMarkup)` icons occurring `>= 2` times into a single zero-size
/// `<svg class="svg-sprite" width="0" height="0" aria-hidden="true"><defs>...</defs></svg>`
/// sprite at the top of `<body>` and replacing each occurrence body with `<use href="#..."/>`.
///
/// Any inner `<defs>…</defs>` (such as SF Symbol luminance `<mask>` cutouts) are lifted directly
/// into the shared `<defs>` with symbol-scoped IDs so `url(#…)` resolves reliably across
/// WebKit, Gecko, and Chromium without colliding across icons.
public enum SVGDeduplicator {
    private struct SVGMatch {
        let range: Range<String.Index>
        let openTag: String
        let viewBox: String
        let inner: String
        let key: String
    }

    public static func deduplicate(_ bodyHTML: String) -> String {
        let matches = scanTopLevelSVGs(in: bodyHTML)
        guard matches.count >= 2 else { return bodyHTML }

        var counts: [String: Int] = [:]
        for match in matches { counts[match.key, default: 0] += 1 }
        let duplicatedKeys = Set(counts.compactMap { $0.value >= 2 ? $0.key : nil })
        guard !duplicatedKeys.isEmpty else { return bodyHTML }

        var symbolIDByKey: [String: String] = [:]
        var defsParts: [String] = []
        var symbolParts: [String] = []
        for match in matches where duplicatedKeys.contains(match.key) && symbolIDByKey[match.key] == nil {
            let shortHex = String(ContentDigest.sha256Hex(Array(match.key.utf8)).prefix(8))
            let symID = "es-\(shortHex)"
            symbolIDByKey[match.key] = symID
            let (liftedDefs, drawBody) = extractAndScopeDefs(from: match.inner, prefix: symID)
            if !liftedDefs.isEmpty { defsParts.append(liftedDefs) }
            symbolParts.append("<symbol id=\"\(symID)\" viewBox=\"\(match.viewBox)\">\(drawBody)</symbol>")
        }

        var out = ""
        out.reserveCapacity(bodyHTML.utf8.count)
        out += "<svg class=\"svg-sprite\" width=\"0\" height=\"0\" aria-hidden=\"true\" focusable=\"false\"><defs>"
        out += defsParts.joined()
        out += symbolParts.joined()
        out += "</defs></svg>"

        var cursor = bodyHTML.startIndex
        for match in matches {
            guard let symID = symbolIDByKey[match.key] else { continue }
            out += bodyHTML[cursor ..< match.range.lowerBound]
            out += "\(match.openTag)<use href=\"#\(symID)\"></use></svg>"
            cursor = match.range.upperBound
        }
        out += bodyHTML[cursor...]
        return out
    }

    private static func scanTopLevelSVGs(in html: String) -> [SVGMatch] {
        var results: [SVGMatch] = []
        var cursor = html.startIndex
        while let openStart = html.range(of: "<svg", range: cursor ..< html.endIndex) {
            let afterTag = openStart.upperBound
            if afterTag < html.endIndex {
                let ch = html[afterTag]
                if ch != " " && ch != ">" && ch != "\n" && ch != "\t" {
                    cursor = afterTag
                    continue
                }
            }
            guard let openEnd = html.range(of: ">", range: afterTag ..< html.endIndex),
                let closeRange = findMatchingSVGClose(in: html, from: openEnd.upperBound)
            else { break }

            let openTag = String(html[openStart.lowerBound ..< openEnd.upperBound])
            let inner = String(html[openEnd.upperBound ..< closeRange.lowerBound])
            cursor = closeRange.upperBound

            guard !inner.isEmpty,
                !inner.contains("<symbol"),
                !inner.contains("<use"),
                !inner.contains("<svg"),
                let viewBox = extractAttribute("viewBox", from: openTag)
            else { continue }

            let key = "\(viewBox)\u{0}\(inner)"
            results.append(
                SVGMatch(
                    range: openStart.lowerBound ..< closeRange.upperBound,
                    openTag: openTag,
                    viewBox: viewBox,
                    inner: inner,
                    key: key
                )
            )
        }
        return results
    }

    private static func findMatchingSVGClose(in html: String, from start: String.Index) -> Range<String.Index>? {
        var depth = 1
        var cursor = start
        while cursor < html.endIndex {
            let nextOpen = html.range(of: "<svg", range: cursor ..< html.endIndex)
            let nextClose = html.range(of: "</svg>", range: cursor ..< html.endIndex)
            guard let close = nextClose else { return nil }
            if let open = nextOpen, open.lowerBound < close.lowerBound {
                let after = open.upperBound
                if after < html.endIndex && (html[after] == " " || html[after] == ">") {
                    depth += 1
                }
                cursor = after
            } else {
                depth -= 1
                if depth == 0 { return close }
                cursor = close.upperBound
            }
        }
        return nil
    }

    private static func extractAttribute(_ name: String, from tag: String) -> String? {
        let needle = " \(name)=\""
        guard let start = tag.range(of: needle),
            let end = tag.range(of: "\"", range: start.upperBound ..< tag.endIndex)
        else { return nil }
        return String(tag[start.upperBound ..< end.lowerBound])
    }

    private static func extractAndScopeDefs(from inner: String, prefix: String) -> (defs: String, body: String) {
        var defs = ""
        var body = ""
        var cursor = inner.startIndex
        for range in delimitedRanges(in: inner, open: "<defs>", close: "</defs>") {
            body += inner[cursor ..< range.outer.lowerBound]
            defs += inner[range.inner]
            cursor = range.outer.upperBound
        }
        body += inner[cursor...]
        guard !defs.isEmpty else { return ("", body) }

        let ids = Set(delimitedRanges(in: defs, open: "id=\"", close: "\"").map { String(defs[$0.inner]) })
        for oldID in ids {
            let newID = "\(prefix)_\(oldID)"
            defs = defs.replacing("id=\"\(oldID)\"", with: "id=\"\(newID)\"")
            defs = defs.replacing("url(#\(oldID))", with: "url(#\(newID))")
            body = body.replacing("url(#\(oldID))", with: "url(#\(newID))")
        }
        return (defs, body)
    }

    private static func delimitedRanges(
        in text: String,
        open: String,
        close: String
    ) -> [(outer: Range<String.Index>, inner: Range<String.Index>)] {
        var out: [(Range<String.Index>, Range<String.Index>)] = []
        var cursor = text.startIndex
        while let start = text.range(of: open, range: cursor ..< text.endIndex),
            let end = text.range(of: close, range: start.upperBound ..< text.endIndex)
        {
            out.append((start.lowerBound ..< end.upperBound, start.upperBound ..< end.lowerBound))
            cursor = end.upperBound
        }
        return out
    }
}
