internal import AemiKernels

/// Lightweight, allocation-conscious CSS value and block minifier accelerated by `AemiKernels`.
public enum CSSMinifier {
    private static let specialSet: AemiKernels.ByteSet? = AemiKernels.ByteSet(" \t\n\r/*\"'".utf8)

    /// Collapses redundant whitespace and strips CSS comments (`/* ... */`) from a CSS value or
    /// query string while preserving quoted strings intact.
    public static func minifyValue(_ input: String) -> String {
        let bytes = Array(input.utf8)
        guard !bytes.isEmpty else { return "" }

        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)

        var index = 0
        var pendingSpace = false
        while index < bytes.count {
            let byte = bytes[index]
            if isWhitespace(byte) {
                if !out.isEmpty { pendingSpace = true }
                index += 1
                continue
            }
            if byte == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "*") {
                index = skipComment(bytes, from: index + 2)
                continue
            }
            if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                if pendingSpace { out.append(UInt8(ascii: " ")) }
                pendingSpace = false
                index = copyQuoted(bytes, from: index, quote: byte, into: &out)
                continue
            }
            if pendingSpace {
                if needsSeparator(before: byte, after: out.last) {
                    out.append(UInt8(ascii: " "))
                }
                pendingSpace = false
            }
            // Fast-skip plain runs via AemiKernels' SIMD ByteSet scanner.
            let nextSpecial = findNextSpecial(bytes, from: index)
            if nextSpecial > index {
                out.append(contentsOf: bytes[index ..< nextSpecial])
                index = nextSpecial
            } else {
                out.append(byte)
                index += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func findNextSpecial(_ bytes: [UInt8], from start: Int) -> Int {
        guard let specialSet else { return start }
        let tail = bytes[start...]
        let rel = tail.withUnsafeBufferPointer { buf -> Int in
            guard let base = buf.baseAddress else { return buf.count }
            return unsafe AemiKernels.firstIndex(inSet: specialSet, base: base, count: buf.count)
        }
        return start + rel
    }

    private static func isWhitespace(_ b: UInt8) -> Bool {
        b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
    }

    private static func skipComment(_ bytes: [UInt8], from start: Int) -> Int {
        var i = start
        while i + 1 < bytes.count {
            if bytes[i] == UInt8(ascii: "*"), bytes[i + 1] == UInt8(ascii: "/") {
                return i + 2
            }
            i += 1
        }
        return bytes.count
    }

    private static func copyQuoted(
        _ bytes: [UInt8],
        from start: Int,
        quote: UInt8,
        into out: inout [UInt8]
    ) -> Int {
        out.append(quote)
        var i = start + 1
        while i < bytes.count {
            let b = bytes[i]
            out.append(b)
            if b == UInt8(ascii: "\\"), i + 1 < bytes.count {
                i += 1
                out.append(bytes[i])
            } else if b == quote {
                return i + 1
            }
            i += 1
        }
        return i
    }

    private static func needsSeparator(before next: UInt8, after prev: UInt8?) -> Bool {
        guard let prev else { return false }
        // Keep space around operators inside calc()/color-mix(), strip around `,`, `:`, `;`, `(`, `)`.
        let tight: [UInt8] = [
            UInt8(ascii: ","), UInt8(ascii: ":"), UInt8(ascii: ";"),
            UInt8(ascii: "{"), UInt8(ascii: "}")
        ]
        if tight.contains(prev) || tight.contains(next) { return false }
        if prev == UInt8(ascii: "(") || next == UInt8(ascii: ")") { return false }
        return true
    }
}
