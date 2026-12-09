internal import AemiLexers
public import EsperluetteHTML

/// Highlights source code into `<span class="tok-...">` HTML using `AemiLexers.SyntaxHighlighter`
/// (23 languages) and ``HTMLWriter``'s SIMD text escaper.
public enum CodeHighlighter {
    /// Resolves a Markdown fenced-code info string (e.g. `"swift"`, `"ts"`, `"sh"`) to an
    /// `AemiLexers.Language`.
    static func language(for infoString: String) -> Language {
        let token =
            infoString.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," }).first
            .map {
                String($0).lowercased()
            } ?? ""
        switch token {
            case "swift": return .swift
            case "objc", "objective-c", "objectivec", "m", "mm": return .objectiveC
            case "kotlin", "kt": return .kotlin
            case "java": return .java
            case "js", "javascript", "mjs", "cjs": return .javascript
            case "ts", "typescript", "mts": return .typescript
            case "c", "h": return .c
            case "cpp", "c++", "cc", "cxx", "hpp": return .cpp
            case "py", "python": return .python
            case "sh", "bash", "zsh", "shell": return .shell
            case "fish": return .fish
            case "rs", "rust": return .rust
            case "go", "golang": return .go
            case "rb", "ruby": return .ruby
            case "lua": return .lua
            case "tla": return .tla
            case "lean": return .lean
            case "html", "xml", "svg": return .html
            case "css", "scss": return .css
            case "json", "jsonc", "json5": return .json
            case "yaml", "yml": return .yaml
            case "toml": return .toml
            default: return .plain
        }
    }

    /// Emits syntax-highlighted HTML for `code` into `writer`.
    public static func highlight(_ code: String, infoString: String, into writer: inout HTMLWriter) {
        let lang = language(for: infoString)
        guard lang != .plain else {
            writer.appendEscapedText(code)
            return
        }
        let bytes = Array(code.utf8)
        let tokens: [HighlightToken]
        if #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, visionOS 26.0, *) {
            tokens = SyntaxHighlighter.tokens(utf8: bytes.span, language: lang)
        } else {
            tokens = bytes.withUnsafeBufferPointer { buf -> [HighlightToken] in
                unsafe SyntaxHighlighter.tokens(utf8: buf.span, language: lang)
            }
        }
        guard !tokens.isEmpty else {
            writer.appendEscapedText(code)
            return
        }
        var cursor = 0
        for tok in tokens {
            let start = tok.byteRange.lowerBound
            let end = min(tok.byteRange.upperBound, bytes.count)
            guard start >= cursor, end > start else { continue }
            if start > cursor {
                writer.appendEscapedText(String(decoding: bytes[cursor ..< start], as: UTF8.self))
            }
            let text = String(decoding: bytes[start ..< end], as: UTF8.self)
            if let cls = cssClass(for: tok.role) {
                writer.element("span", attributes: [("class", cls)]) { $0.appendEscapedText(text) }
            } else {
                writer.appendEscapedText(text)
            }
            cursor = end
        }
        if cursor < bytes.count {
            writer.appendEscapedText(String(decoding: bytes[cursor...], as: UTF8.self))
        }
    }

    private static func cssClass(for role: HighlightRole) -> String? {
        switch role {
            case .keyword, .keywordFunction, .keywordReturn, .keywordOperator, .boolean:
                "tok-kw"
            case .type, .typeBuiltin, .typeParameter, .typeDeclaration, .constructor:
                "tok-type"
            case .string, .stringSpecial, .stringEscape, .regex:
                "tok-string"
            case .comment, .commentDocumentation:
                "tok-comment"
            case .attribute, .functionMacro, .tag:
                "tok-attr"
            case .number, .numberFloat, .constant, .constantBuiltin:
                "tok-num"
            default:
                nil
        }
    }
}
