/// Converts the element open/close events of a render pass into the CommonMark/GFM "twin" served to
/// agents as `text/markdown`.
///
/// Both ``Element`` and the generated HTML5 DSL (`HTMLTreeEntry`) report every element here, so the
/// twin keeps headings, paragraphs, lists, links, images, emphasis, code, quotes and simple tables.
/// Subtrees that carry no meaning for a reader (`svg`, `script`, `style`, `[hidden]`,
/// `[aria-hidden=true]`, and anything marked `data-markdown="skip"`) are omitted.
public struct MarkdownTwinEmitter: Sendable {
    /// Private-use scalar marking an inline boundary (`span`, `a`, …); ``normalize(_:)`` turns it into
    /// a single space unless punctuation or whitespace already separates the neighbours.
    static let softBreak: Character = "\u{E000}"

    private enum Kind: Sendable { case plain, list, link, pre, table, tableRow }

    private struct Frame: Sendable {
        let suffix: String
        let suppresses: Bool
        let kind: Kind
    }

    private struct TableState: Sendable {
        var cells = 0
        var rowHasHeader = false
        var separatorEmitted = false
    }

    private var frames: [Frame] = []
    private var suppressDepth = 0
    private var linkDepth = 0
    private var preDepth = 0
    /// `nil` for an unordered list, otherwise the number of the last emitted item.
    private var lists: [Int?] = []
    private var tables: [TableState] = []

    public init() {}

    var isSuppressed: Bool { suppressDepth > 0 }
    var isPreformatted: Bool { preDepth > 0 }
    var isInTable: Bool { !tables.isEmpty }

    private enum TagRole { case suppressed, block, inlineSeparated, other }

    private static let suppressedTagList = " script style template noscript svg canvas head "
    private static let blockTagList =
        " div section article header footer main nav aside figure figcaption details summary address form fieldset dl dt dd hgroup search caption "
    private static let inlineTagList = " span time small label "

    private static func tagRole(_ tag: String) -> TagRole {
        let needle = " \(tag) "
        if suppressedTagList.contains(needle) { return .suppressed }
        if blockTagList.contains(needle) { return .block }
        if inlineTagList.contains(needle) { return .inlineSeparated }
        return .other
    }

    private static let inlineWrappers: [String: (String, String)] = [
        "strong": ("**", "**"), "b": ("**", "**"),
        "em": ("*", "*"), "i": ("*", "*"),
        "del": ("~~", "~~"), "s": ("~~", "~~")
    ]

    // MARK: - Events

    /// Registers an opening tag and returns the Markdown to append before its content.
    mutating func open(tag rawTag: String, attributes: [(String, String?)], isVoid: Bool) -> String {
        let tag = rawTag.lowercased()
        if suppressDepth > 0 || Self.shouldSuppress(tag, attributes) {
            return recordSuppressed(isVoid: isVoid, alreadySuppressed: suppressDepth > 0)
        }
        if let voidOutput = renderVoidTag(tag, attributes: attributes) { return voidOutput }

        let compact = linkDepth > 0 || !lists.isEmpty || preDepth > 0
        let block: (String, String) = compact ? (" ", " ") : ("\n\n", "\n\n")
        let (prefix, suffix, kind) = openContainer(tag: tag, attributes: attributes, compact: compact, block: block)
        if !isVoid { frames.append(Frame(suffix: suffix, suppresses: false, kind: kind)) }
        return prefix
    }

    private mutating func recordSuppressed(isVoid: Bool, alreadySuppressed: Bool) -> String {
        if !isVoid {
            frames.append(Frame(suffix: "", suppresses: !alreadySuppressed, kind: .plain))
            if !alreadySuppressed { suppressDepth += 1 }
        }
        return ""
    }

    private func renderVoidTag(_ tag: String, attributes: [(String, String?)]) -> String? {
        switch tag {
            case "br": return preDepth > 0 ? "\n" : (linkDepth > 0 ? " " : "\\\n")
            case "hr": return "\n\n---\n\n"
            case "img":
                guard let src = Self.attribute("src", in: attributes), !src.isEmpty else { return "" }
                let alt = Self.attribute("alt", in: attributes) ?? ""
                return "![\(Self.escapeText(alt, inTable: false))](\(Self.escapeURL(src)))"
            default: return nil
        }
    }

    private mutating func openContainer(
        tag: String,
        attributes: [(String, String?)],
        compact: Bool,
        block: (String, String)
    ) -> (String, String, Kind) {
        if let wrap = Self.inlineWrappers[tag] { return (wrap.0, wrap.1, .plain) }
        if tag.count == 2, tag.hasPrefix("h"), let level = Int(tag.dropFirst()), (1 ... 6).contains(level) {
            return compact
                ? (block.0, block.1, .plain) : ("\n\n\(String(repeating: "#", count: level)) ", "\n\n", .plain)
        }
        if let structural = openStructuralTag(tag: tag, attributes: attributes, compact: compact, block: block) {
            return structural
        }
        switch Self.tagRole(tag) {
            case .block: return (block.0, block.1, .plain)
            case .inlineSeparated where preDepth == 0: return ("", String(Self.softBreak), .plain)
            default: return ("", "", .plain)
        }
    }

    private mutating func openStructuralTag(
        tag: String,
        attributes: [(String, String?)],
        compact: Bool,
        block: (String, String)
    ) -> (String, String, Kind)? {
        switch tag {
            case "p": return (block.0, block.1, .plain)
            case "blockquote": return (compact ? block.0 : "\n\n> ", block.1, .plain)
            case "ul", "ol": return openList(ordered: tag == "ol", attributes: attributes)
            case "li": return (nextListMarker(), "", .plain)
            case "pre":
                preDepth += 1
                return ("\n\n```\n", "\n```\n\n", .pre)
            case "code": return preDepth == 0 ? ("`", "`", .plain) : ("", "", .plain)
            case "a": return openLink(attributes: attributes)
            case "table", "tr", "th", "td": return openTableTag(tag)
            default: return nil
        }
    }

    private mutating func openList(ordered: Bool, attributes: [(String, String?)]) -> (String, String, Kind) {
        let nested = !lists.isEmpty
        let start = ordered ? (Int(Self.attribute("start", in: attributes) ?? "1") ?? 1) - 1 : nil
        lists.append(start)
        return nested ? ("\n", "\n", .list) : ("\n\n", "\n\n", .list)
    }

    private mutating func openLink(attributes: [(String, String?)]) -> (String, String, Kind) {
        guard let href = Self.attribute("href", in: attributes), !href.isEmpty else {
            return ("", String(Self.softBreak), .plain)
        }
        linkDepth += 1
        return ("[", "](\(Self.escapeURL(href)))\(Self.softBreak)", .link)
    }

    private mutating func openTableTag(_ tag: String) -> (String, String, Kind) {
        if tag == "table" {
            tables.append(TableState())
            return ("\n\n", "\n\n", .table)
        }
        if tag == "tr" { return ("\n|", "", .tableRow) }
        if !tables.isEmpty {
            tables[tables.count - 1].cells += 1
            if tag == "th" { tables[tables.count - 1].rowHasHeader = true }
        }
        return (" ", " |", .plain)
    }

    /// Registers a closing tag and returns the Markdown to append after its content.
    mutating func close() -> String {
        guard let frame = frames.popLast() else { return "" }
        if frame.suppresses {
            suppressDepth -= 1
            return ""
        }
        var out = suppressDepth == 0 ? frame.suffix : ""
        switch frame.kind {
            case .list: lists.removeLast()
            case .link: linkDepth -= 1
            case .pre: preDepth -= 1
            case .table: tables.removeLast()
            case .tableRow:
                if var state = tables.last {
                    if state.rowHasHeader, !state.separatorEmitted, state.cells > 0 {
                        out += "\n|" + String(repeating: " --- |", count: state.cells)
                        state.separatorEmitted = true
                    }
                    state.cells = 0
                    state.rowHasHeader = false
                    tables[tables.count - 1] = state
                }
            case .plain: break
        }
        return out
    }

    private mutating func nextListMarker() -> String {
        guard let last = lists.indices.last else { return "\n- " }
        let indent = String(repeating: "  ", count: last)
        if let counter = lists[last] {
            lists[last] = counter + 1
            return "\n\(indent)\(counter + 1). "
        }
        return "\n\(indent)- "
    }

    // MARK: - Helpers

    private static func shouldSuppress(_ tag: String, _ attributes: [(String, String?)]) -> Bool {
        if tagRole(tag) == .suppressed { return true }
        for (name, value) in attributes {
            switch name {
                case "hidden": if value != "false" { return true }
                case "aria-hidden": if value == "true" { return true }
                case "data-markdown": if value == "skip" { return true }
                default: continue
            }
        }
        return false
    }

    private static func attribute(_ name: String, in attributes: [(String, String?)]) -> String? {
        attributes.first { $0.0 == name }?.1
    }

    static func escapeText(_ text: String, inTable: Bool) -> String {
        replaceCharacters(in: text) { ch in
            if ch == "|" { return inTable ? "\\|" : nil }
            return "\\`*[<>]".contains(ch) && ch != ">" ? "\\\(ch)" : nil
        }
    }

    private static func escapeURL(_ url: String) -> String {
        let replacements: [Character: String] = [" ": "%20", "(": "%28", ")": "%29"]
        return replaceCharacters(in: url) { replacements[$0] }
    }

    private static func replaceCharacters(in text: String, replacement: (Character) -> String?) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for ch in text {
            if let rep = replacement(ch) { out.append(rep) } else { out.append(ch) }
        }
        return out
    }
}
