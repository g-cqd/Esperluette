/// French typographic spacing helpers (narrow no-break space `U+202F` before `: ; ! ?` and inside `« »`).
public enum FrenchTypography {
    public static let narrowNoBreakSpace = "\u{202F}"

    public static func normalizeSpacing(_ input: String) -> String {
        guard input.contains(where: { $0 == ":" || $0 == ";" || $0 == "!" || $0 == "?" || $0 == "«" || $0 == "»" })
        else {
            return input
        }
        let chars = Array(input)
        var out: [Character] = []
        out.reserveCapacity(chars.count + 4)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == " " || c == "\u{00A0}", i + 1 < chars.count, isHighPunctuation(chars[i + 1]) {
                out.append("\u{202F}")
                i += 1
                continue
            }
            if c == "«" {
                out.append(c)
                if i + 1 < chars.count && (chars[i + 1] == " " || chars[i + 1] == "\u{00A0}") {
                    out.append("\u{202F}")
                    i += 2
                    continue
                }
            } else {
                out.append(c)
            }
            i += 1
        }
        return String(out)
    }

    private static func isHighPunctuation(_ c: Character) -> Bool {
        c == ":" || c == ";" || c == "!" || c == "?" || c == "»"
    }
}
