internal import CEsperluetteKernels

/// Selects SIMD (NEON/AVX2/SSE2) vs scalar backend for differential testing and benchmarking.
public enum KernelBackend: Sendable, Hashable {
    case simd
    case scalar
}

/// Harvests the exact set of Unicode scalar codepoints used across rendered HTML & CSS buffers
/// to feed default-on font thinning.
///
/// Uses `CEsperluetteKernels`' NEON/AVX2/SSE2 scan to bypass scalar UTF-8 decoding on pure-ASCII
/// buffers and accumulate the 128-bit ASCII bitmap branchlessly.
public struct CodepointHarvester: Sendable {
    public private(set) var asciiLo: UInt64 = 0
    public private(set) var asciiHi: UInt64 = 0
    public private(set) var nonASCII: Set<UInt32> = []

    /// Baseline Latin + French punctuation + `U+202F` narrow no-break space always kept in thinned fonts.
    public static let defaultBaseline: [UInt32] = {
        var cps = Array(UInt32(0x20) ... UInt32(0x7E))
        let extra =
            "àâäçèéêëîïôöùûüÿœæÀÂÄÇÈÉÊËÎÏÔÖÙÛÜŸŒÆ\u{00A0}\u{00A9}\u{00AB}\u{00BB}\u{00B7}\u{2009}\u{2013}\u{2014}\u{2018}\u{2019}\u{201C}\u{201D}\u{2026}\u{202F}"
        cps.append(contentsOf: extra.unicodeScalars.map(\.value))
        return cps
    }()

    public init(includeBaseline: Bool = true) {
        if includeBaseline {
            for cp in Self.defaultBaseline {
                insert(cp)
            }
        }
    }

    public mutating func insert(_ codepoint: UInt32) {
        if codepoint < 64 {
            asciiLo |= (UInt64(1) << codepoint)
        } else if codepoint < 128 {
            asciiHi |= (UInt64(1) << (codepoint - 64))
        } else {
            nonASCII.insert(codepoint)
        }
    }

    /// Scans `bytes` (UTF-8), recording all ASCII & non-ASCII codepoints found.
    public mutating func harvest(_ bytes: [UInt8], backend: KernelBackend = .simd) {
        guard !bytes.isEmpty else { return }
        var bitmap: (UInt64, UInt64) = (asciiLo, asciiHi)
        var firstNonASCII: Int = bytes.count

        // SAFETY: `buf.baseAddress` is valid for `buf.count` bytes; `&bitmap.0` points to two contiguous
        // `UInt64` words matching `uint64_t ascii_bitmap[2]`.
        let pureASCII: Bool = bytes.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return true }
            return withUnsafeMutablePointer(to: &bitmap) { pairPtr in
                let words = unsafe UnsafeMutableRawPointer(pairPtr).assumingMemoryBound(to: UInt64.self)
                switch backend {
                    case .simd:
                        return unsafe esp_utf8_ascii_bitmap(base, buf.count, words, &firstNonASCII)
                    case .scalar:
                        return unsafe esp_utf8_ascii_bitmap_scalar(base, buf.count, words, &firstNonASCII)
                }
            }
        }
        asciiLo = bitmap.0
        asciiHi = bitmap.1
        guard !pureASCII, firstNonASCII < bytes.count else { return }

        let tail = String(decoding: bytes[firstNonASCII...], as: UTF8.self)
        for scalar in tail.unicodeScalars where scalar.value >= 0x80 {
            nonASCII.insert(scalar.value)
        }
    }

    public mutating func harvest(_ text: String, backend: KernelBackend = .simd) {
        harvest(Array(text.utf8), backend: backend)
    }

    /// Returns all harvested codepoints in ascending order.
    public var sortedCodepoints: [UInt32] {
        var result: [UInt32] = []
        result.reserveCapacity(asciiLo.nonzeroBitCount + asciiHi.nonzeroBitCount + nonASCII.count)
        appendBits(asciiLo, base: 0, into: &result)
        appendBits(asciiHi, base: 64, into: &result)
        result.append(contentsOf: nonASCII.sorted())
        return result
    }

    /// Formats harvested codepoints into a compact `U+XXXX-YYYY` range list for `hb-subset` / `pyftsubset`.
    public var unicodeRangeArgument: String {
        let cps = sortedCodepoints
        guard !cps.isEmpty else { return "" }
        var parts: [String] = []
        var rangeStart = cps[0]
        var rangeEnd = cps[0]
        for cp in cps.dropFirst() {
            if cp == rangeEnd + 1 {
                rangeEnd = cp
            } else {
                parts.append(formatRange(rangeStart, rangeEnd))
                rangeStart = cp
                rangeEnd = cp
            }
        }
        parts.append(formatRange(rangeStart, rangeEnd))
        return parts.joined(separator: ",")
    }

    /// Collapses runs of ASCII whitespace (` `, `\t`, `\n`, `\r`) via `CEsperluetteKernels`.
    public static func collapseWhitespace(_ bytes: [UInt8], backend: KernelBackend = .simd) -> [UInt8] {
        guard !bytes.isEmpty else { return [] }
        var output = [UInt8](repeating: 0, count: bytes.count)
        // SAFETY: `output` has `bytes.count` disjoint writable bytes.
        let written: Int = bytes.withUnsafeBufferPointer { srcBuf in
            output.withUnsafeMutableBufferPointer { dstBuf in
                guard let srcBase = srcBuf.baseAddress, let dstBase = dstBuf.baseAddress else { return 0 }
                switch backend {
                    case .simd:
                        return unsafe esp_collapse_ws(dstBase, srcBase, srcBuf.count)
                    case .scalar:
                        return unsafe esp_collapse_ws_scalar(dstBase, srcBase, srcBuf.count)
                }
            }
        }
        if written < output.count {
            output.removeSubrange(written ..< output.count)
        }
        return output
    }

    private func appendBits(_ word: UInt64, base: UInt32, into out: inout [UInt32]) {
        var w = word
        while w != 0 {
            let bit = UInt32(w.trailingZeroBitCount)
            out.append(base + bit)
            w &= w - 1
        }
    }

    private func formatRange(_ start: UInt32, _ end: UInt32) -> String {
        let a = String(start, radix: 16, uppercase: true)
        if start == end { return "U+\(a)" }
        let b = String(end, radix: 16, uppercase: true)
        return "U+\(a)-\(b)"
    }
}
