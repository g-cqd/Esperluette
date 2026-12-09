internal import AemiKernels

/// Byte-buffer HTML5 writer using `AemiKernels.copyUntilControlOrAny` (NEON/AVX2/SSE2/scalar)
/// for fused scan-and-copy escaping of text nodes and attribute values.
public struct HTMLWriter: Sendable {
    public private(set) var bytes: [UInt8] = []

    /// HTML5 void elements that never emit a closing tag (WHATWG §13.1.2).
    private static let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"
    ]

    public init(capacity: Int = 4096) {
        bytes.reserveCapacity(capacity)
    }

    /// UTF-8 string view of the rendered HTML.
    public var string: String {
        String(decoding: bytes, as: UTF8.self)
    }

    /// Appends trusted raw HTML bytes verbatim without escaping.
    public mutating func appendRaw(_ raw: String) {
        bytes.append(contentsOf: raw.utf8)
    }

    /// Appends raw ASCII byte directly.
    public mutating func appendByte(_ byte: UInt8) {
        bytes.append(byte)
    }

    /// Escapes `&`, `<`, `>` in text content using `AemiKernels`' fused SIMD scan-and-copy kernel.
    public mutating func appendEscapedText(_ text: String) {
        let src = Array(text.utf8)
        guard !src.isEmpty else { return }
        appendEscapedBytes(src, escapeQuotes: false)
    }

    /// Escapes `&`, `<`, `>`, `"`, `'` in quoted attribute values via SIMD scan-and-copy.
    public mutating func appendEscapedAttribute(_ value: String) {
        let src = Array(value.utf8)
        guard !src.isEmpty else { return }
        appendEscapedBytes(src, escapeQuotes: true)
    }

    /// Writes an opening tag and its attributes (`<tag a="b">`).
    public mutating func openTag(_ tag: String, attributes: [(String, String?)] = []) {
        appendByte(UInt8(ascii: "<"))
        appendRaw(tag)
        for (name, value) in attributes {
            appendByte(UInt8(ascii: " "))
            appendRaw(name)
            if let value {
                appendRaw("=\"")
                appendEscapedAttribute(value)
                appendByte(UInt8(ascii: "\""))
            }
        }
        appendByte(UInt8(ascii: ">"))
    }

    /// Writes a closing tag (`</tag>`), doing nothing for HTML5 void elements.
    public mutating func closeTag(_ tag: String) {
        guard !Self.voidTags.contains(tag) else { return }
        appendRaw("</")
        appendRaw(tag)
        appendByte(UInt8(ascii: ">"))
    }

    /// Returns `true` for HTML5 void elements (`<meta>`, `<link>`, `<img>`, etc.).
    public static func isVoidTag(_ tag: String) -> Bool {
        voidTags.contains(tag)
    }

    /// Writes an opening tag, attributes, optional children, and closing tag (omitted for void tags).
    public mutating func element(
        _ tag: String,
        attributes: [(String, String?)] = [],
        body: (inout HTMLWriter) -> Void = { _ in }
    ) {
        openTag(tag, attributes: attributes)
        if !Self.voidTags.contains(tag) {
            body(&self)
            closeTag(tag)
        }
    }

    /// Single-pass SIMD-accelerated escaper. Copies clean runs directly into `bytes` via
    /// `AemiKernels.copyUntilControlOrAny`, falling back to entity emission only on sentinel bytes.
    private mutating func appendEscapedBytes(_ src: [UInt8], escapeQuotes: Bool) {
        let total = src.count
        let n0 = UInt8(ascii: "&")
        let n1 = UInt8(ascii: "<")
        let n2 = UInt8(ascii: ">")
        let n3 = escapeQuotes ? UInt8(ascii: "\"") : n0
        let n4 = escapeQuotes ? UInt8(ascii: "'") : n0

        var cursor = 0
        var chunk = [UInt8](repeating: 0, count: total)
        while cursor < total {
            let remaining = total - cursor
            // SAFETY: `src` has at least `cursor + remaining` bytes and `chunk` has `total >= remaining`
            // disjoint writable bytes.
            let copied = src.withUnsafeBufferPointer { srcBuf in
                chunk.withUnsafeMutableBufferPointer { dstBuf in
                    guard let srcBase = srcBuf.baseAddress, let dstBase = dstBuf.baseAddress else { return 0 }
                    return unsafe AemiKernels.copyUntilControlOrAny(
                        dst: dstBase,
                        src: srcBase.advanced(by: cursor),
                        count: remaining,
                        n0,
                        n1,
                        n2,
                        n3,
                        n4
                    )
                }
            }
            if copied > 0 {
                bytes.append(contentsOf: chunk[0 ..< copied])
                cursor += copied
            }
            if cursor >= total { break }
            let b = src[cursor]
            switch b {
                case UInt8(ascii: "&"): bytes.append(contentsOf: "&amp;".utf8)
                case UInt8(ascii: "<"): bytes.append(contentsOf: "&lt;".utf8)
                case UInt8(ascii: ">"): bytes.append(contentsOf: "&gt;".utf8)
                case UInt8(ascii: "\"") where escapeQuotes: bytes.append(contentsOf: "&quot;".utf8)
                case UInt8(ascii: "'") where escapeQuotes: bytes.append(contentsOf: "&#39;".utf8)
                default:
                    // Control bytes (`< 0x20`) like `\n`, `\t`, `\r` are legal in HTML text; pass through.
                    bytes.append(b)
            }
            cursor += 1
        }
    }
}
