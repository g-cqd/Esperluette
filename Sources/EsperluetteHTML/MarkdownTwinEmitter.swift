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

    // MARK: - Events

    /// Registers an opening tag and returns the Markdown to append before its content.
    mutating func open(tag rawTag: String, attributes: [(String, String?)], isVoid: Bool) -> String {
        let tag = rawTag.lowercased()
        if suppressDepth > 0 {
            if !isVoid { frames.append(Frame(suffix: "", suppresses: false, kind: .plain)) }
            return ""
        }
        if Self.shouldSuppress(tag, attributes) {
            if !isVoid {
                frames.append(Frame(suffix: "", suppresses: true, kind: .plain))
                suppressDepth += 1
            }
            return ""
        }
        let compact = linkDepth > 0 || !lists.isEmpty || preDepth > 0
        let block: (String, String) = compact ? (" ", " ") : ("\n\n", "\n\n")
        var prefix = ""
        var suffix = ""
        var kind = Kind.plain

        switch tag {
            case "h1", "h2", "h3", "h4", "h5", "h6":
                let level = Int(tag.dropFirst()) ?? 1
                (prefix, suffix) = compact ? block : ("\n\n\(String(repeating: "#", count: level)) ", "\n\n")
            case "p", "blockquote":
                (prefix, suffix) = block
                if tag == "blockquote", !compact { prefix = "\n\n> " }
            case "ul", "ol":
                let nested = !lists.isEmpty
                let start = tag == "ol" ? (Int(Self.attribute("start", in: attributes) ?? "1") ?? 1) - 1 : nil
                lists.append(tag == "ol" ? start : nil)
                kind = .list
                (prefix, suffix) = nested ? ("\n", "\n") : ("\n\n", "\n\n")
            case "li":
                prefix = nextListMarker()
            case "pre":
                preDepth += 1
                kind = .pre
                (prefix, suffix) = ("\n\n```\n", "\n```\n\n")
            case "code":
                if preDepth == 0 { (prefix, suffix) = ("`", "`") }
            case "strong", "b": (prefix, suffix) = ("**", "**")
            case "em", "i": (prefix, suffix) = ("*", "*")
            case "del", "s": (prefix, suffix) = ("~~", "~~")
            case "a":
                if let href = Self.attribute("href", in: attributes), !href.isEmpty {
                    linkDepth += 1
                    kind = .link
                    prefix = "["
                    suffix = "](\(Self.escapeURL(href)))\(Self.softBreak)"
                } else {
                    suffix = String(Self.softBreak)
                }
            case "br": return preDepth > 0 ? "\n" : (linkDepth > 0 ? " " : "\\\n")
            case "hr": return "\n\n---\n\n"
            case "img":
                guard let src = Self.attribute("src", in: attributes), !src.isEmpty else { return "" }
                let alt = Self.attribute("alt", in: attributes) ?? ""
                return "![\(Self.escapeText(alt, inTable: false))](\(Self.escapeURL(src)))"
            case "table":
                tables.append(TableState())
                kind = .table
                (prefix, suffix) = ("\n\n", "\n\n")
            case "tr":
                kind = .tableRow
                prefix = "\n|"
            case "th", "td":
                if !tables.isEmpty {
                    tables[tables.count - 1].cells += 1
                    if tag == "th" { tables[tables.count - 1].rowHasHeader = true }
                }
                (prefix, suffix) = (" ", " |")
            default:
                switch Self.tagRole(tag) {
                    case .block: (prefix, suffix) = block
                    case .inlineSeparated where preDepth == 0: suffix = String(Self.softBreak)
                    default: break
                }
        }
        if !isVoid { frames.append(Frame(suffix: suffix, suppresses: false, kind: kind)) }
        return prefix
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
