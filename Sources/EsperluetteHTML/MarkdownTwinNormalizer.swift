extension MarkdownTwinEmitter {
    static func collapseWhitespace(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        var previousWasSpace = false
        for ch in text {
            if ch.isWhitespace {
                if !previousWasSpace { out.append(" ") }
                previousWasSpace = true
            } else {
                out.append(ch)
                previousWasSpace = false
            }
        }
        return out
    }

    /// Final pass over the emitted twin: resolves inline boundaries, tightens link brackets, drops empty
    /// links and collapses blank lines. Fenced code blocks pass through untouched.
    static func normalize(_ raw: String, title: String? = nil) -> String {
        var lines: [String] = []
        var inFence = false
        for rawLine in raw.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if line.hasPrefix("```") {
                inFence.toggle()
                lines.append(line)
                continue
            }
            if inFence {
                lines.append(line)
                continue
            }
            let tidied = tidy(line)
            if let title, tidied.hasPrefix("# ") {
                // The page title is emitted once by the caller; other H1s are demoted.
                if tidied.dropFirst(2) != title { lines.append("#" + tidied) }
                continue
            }
            lines.append(tidied)
        }

        var out: [String] = []
        var blank = 0
        var fenced = false
        for line in lines {
            if line.hasPrefix("```") { fenced.toggle() }
            if !fenced, line.allSatisfy(\.isWhitespace) {
                blank += 1
                if blank > 1 || out.isEmpty { continue }
                out.append("")
            } else {
                blank = 0
                out.append(line)
            }
        }
        while out.last?.isEmpty == true { out.removeLast() }
        return out.joined(separator: "\n")
    }

    private static let closingPunctuation: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "}", "…", "·", "|"]

    private static func tidy(_ line: String) -> String {
        let indentCount = line.prefix { $0 == " " }.count
        let indent = String(line.prefix(indentCount))
        var out = ""
        var pendingBreak = false
        var previous: Character = " "
        for ch in line.dropFirst(indentCount) {
            if ch == softBreak {
                pendingBreak = true
                continue
            }
            if ch == " " {
                if previous != " " { out.append(ch) }
                previous = " "
                pendingBreak = false
                continue
            }
            if pendingBreak, previous != " ", !closingPunctuation.contains(ch) { out.append(" ") }
            pendingBreak = false
            out.append(ch)
            previous = ch
        }
        out = removeEmptyLinks(out)
        out = out.replacingOccurrences(of: "[ ", with: "[").replacingOccurrences(of: " ](", with: "](")
        while out.hasSuffix(" ") { out.removeLast() }
        return out.isEmpty ? "" : indent + out
    }

    /// Removes `[](url)` links (icon-only anchors) while keeping image syntax `![](url)` intact.
    private static func removeEmptyLinks(_ text: String) -> String {
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            if text[index...].hasPrefix("[]("), !(result.last == "!") {
                var cursor = text.index(index, offsetBy: 3)
                while cursor < text.endIndex, text[cursor] != ")" { cursor = text.index(after: cursor) }
                if cursor < text.endIndex {
                    index = text.index(after: cursor)
                    continue
                }
            }
            result.append(text[index])
            index = text.index(after: index)
        }
        return result
    }
}

extension String {
    fileprivate func replacingOccurrences(of target: String, with replacement: String) -> String {
        guard !target.isEmpty else { return self }
        var out = ""
        var index = startIndex
        while index < endIndex {
            if self[index...].hasPrefix(target) {
                out += replacement
                index = self.index(index, offsetBy: target.count)
            } else {
                out.append(self[index])
                index = self.index(after: index)
            }
        }
        return out
    }
}
