internal import AemiKernels

/// Zero-intermediate-allocation SIMD HTML5 writer using `AemiKernels.copyUntilControlOrAny`
/// (NEON/AVX2/SSE2/scalar) over stack-allocated staging chunks and `String.withUTF8`.
public struct HTMLWriter: Sendable {
    public private(set) var bytes: [UInt8] = []

    /// HTML5 void elements that never emit a closing tag (WHATWG §13.1.2).
    private static let voidTags: Set<String> = Set(
        "area,base,br,col,embed,hr,img,input,link,meta,param,source,track,wbr".split(separator: ",").map(String.init)
    )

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

    /// Escapes `&`, `<`, `>` in text content via zero-alloc `String.withUTF8` + SIMD scan-and-copy.
    public mutating func appendEscapedText(_ text: String) {
        guard !text.isEmpty else { return }
        var copy = text
        copy.withUTF8 { buf in
            unsafe appendEscapedBuffer(buf, escapeQuotes: false)
        }
    }

    /// Escapes `&`, `<`, `>` in raw UTF-8 text bytes without intermediate `String` round-tripping.
    public mutating func appendEscapedUTF8(_ src: [UInt8], escapeQuotes: Bool = false) {
        guard !src.isEmpty else { return }
        src.withUnsafeBufferPointer { buf in
            unsafe appendEscapedBuffer(buf, escapeQuotes: escapeQuotes)
        }
    }

    /// Escapes `&`, `<`, `>` in an `ArraySlice<UInt8>` with zero heap allocations.
    public mutating func appendEscapedUTF8(_ slice: ArraySlice<UInt8>, escapeQuotes: Bool = false) {
        guard !slice.isEmpty else { return }
        slice.withUnsafeBufferPointer { buf in
            unsafe appendEscapedBuffer(buf, escapeQuotes: escapeQuotes)
        }
    }

    /// Escapes `&`, `<`, `>`, `"`, `'` in quoted attribute values via zero-alloc SIMD scan-and-copy.
    public mutating func appendEscapedAttribute(_ value: String) {
        guard !value.isEmpty else { return }
        var copy = value
        copy.withUTF8 { buf in
            unsafe appendEscapedBuffer(buf, escapeQuotes: true)
        }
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

    /// Single-pass zero-heap-allocation fused SIMD escaper (`AemiKernels.escapeHTMLText` /
    /// `AemiKernels.escapeHTMLAttribute`): ignores `\n`/`\t`/`\r` control bytes (no false stops per
    /// line of code) and emits HTML entities directly in C into 4 KiB stack-staged chunks.
    @unsafe
    private mutating func appendEscapedBuffer(_ src: UnsafeBufferPointer<UInt8>, escapeQuotes: Bool) {
        guard let srcBase = src.baseAddress, !src.isEmpty else { return }
        let total = src.count
        bytes.reserveCapacity(bytes.count + total)
        let stackCap = max(64, min(total + 32, 4096))

        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: stackCap) { scratch in
            guard let dstBase = scratch.baseAddress else { return }
            var cursor = 0
            while cursor < total {
                let remaining = total - cursor
                let res: (written: Int, consumed: Int) =
                    if escapeQuotes {
                        unsafe AemiKernels.escapeHTMLAttribute(
                            dst: dstBase,
                            dstCap: stackCap,
                            src: srcBase.advanced(by: cursor),
                            srcLen: remaining
                        )
                    } else {
                        unsafe AemiKernels.escapeHTMLText(
                            dst: dstBase,
                            dstCap: stackCap,
                            src: srcBase.advanced(by: cursor),
                            srcLen: remaining
                        )
                    }
                if res.written > 0 {
                    unsafe bytes.append(contentsOf: UnsafeBufferPointer(start: dstBase, count: res.written))
                }
                if res.consumed == 0 { break }
                cursor += res.consumed
            }
        }
    }
}
