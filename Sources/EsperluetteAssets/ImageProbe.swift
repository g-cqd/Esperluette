internal import Foundation

/// Intrinsic pixel dimensions read directly from image headers (PNG, JPEG, WebP, SVG)
/// with zero external tools and full macOS + Linux compatibility.
public struct ImageDimensions: Sendable, Hashable {
    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

public enum ImageProbe {
    /// Probes intrinsic pixel dimensions for PNG, JPEG, WebP, or SVG files on disk.
    public static func dimensions(atPath path: String) -> ImageDimensions? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else {
            return nil
        }
        let bytes = Array(data.prefix(65_536))
        return probePNG(bytes) ?? probeWebP(bytes) ?? probeJPEG(bytes) ?? probeSVG(bytes)
    }

    private static func readUint(_ b: [UInt8], at i: Int, count: Int, bigEndian: Bool) -> Int {
        var acc = 0
        for offset in 0 ..< count {
            let idx = bigEndian ? (i + offset) : (i + count - 1 - offset)
            acc = (acc << 8) | Int(b[idx])
        }
        return acc
    }

    private static func hasBytes(_ b: [UInt8], at offset: Int, _ expected: [UInt8]) -> Bool {
        guard b.count >= offset + expected.count else { return false }
        for (i, byte) in expected.enumerated() where b[offset + i] != byte { return false }
        return true
    }

    private static func probePNG(_ b: [UInt8]) -> ImageDimensions? {
        guard b.count >= 24, hasBytes(b, at: 0, [0x89, 0x50, 0x4E, 0x47]) else { return nil }
        let w = readUint(b, at: 16, count: 4, bigEndian: true)
        let h = readUint(b, at: 20, count: 4, bigEndian: true)
        return (w > 0 && h > 0) ? ImageDimensions(width: w, height: h) : nil
    }

    private static func probeWebP(_ b: [UInt8]) -> ImageDimensions? {
        guard b.count >= 30, hasBytes(b, at: 0, [0x52, 0x49, 0x46, 0x46]), hasBytes(b, at: 8, [0x57, 0x45, 0x42, 0x50])
        else { return nil }
        let chunk = String(decoding: b[12 ..< 16], as: UTF8.self)
        if chunk == "VP8X" {
            return ImageDimensions(
                width: 1 + readUint(b, at: 24, count: 3, bigEndian: false),
                height: 1 + readUint(b, at: 27, count: 3, bigEndian: false)
            )
        }
        if chunk == "VP8L", b[20] == 0x2F {
            let bits = UInt32(b[21]) | (UInt32(b[22]) << 8) | (UInt32(b[23]) << 16) | (UInt32(b[24]) << 24)
            return ImageDimensions(width: Int(bits & 0x3FFF) + 1, height: Int((bits >> 14) & 0x3FFF) + 1)
        }
        if chunk == "VP8 ", b[23] == 0x9D, b[24] == 0x01, b[25] == 0x2A {
            let w = Int(UInt16(b[26]) | (UInt16(b[27]) << 8)) & 0x3FFF
            let h = Int(UInt16(b[28]) | (UInt16(b[29]) << 8)) & 0x3FFF
            return (w > 0 && h > 0) ? ImageDimensions(width: w, height: h) : nil
        }
        return nil
    }

    private static func probeJPEG(_ b: [UInt8]) -> ImageDimensions? {
        guard b.count >= 4, b[0] == 0xFF, b[1] == 0xD8 else { return nil }
        var i = 2
        while i + 9 < b.count {
            guard b[i] == 0xFF else {
                i += 1
                continue
            }
            let marker = b[i + 1]
            if marker == 0xC0 || marker == 0xC1 || marker == 0xC2 {
                let h = (Int(b[i + 5]) << 8) | Int(b[i + 6])
                let w = (Int(b[i + 7]) << 8) | Int(b[i + 8])
                return (w > 0 && h > 0) ? ImageDimensions(width: w, height: h) : nil
            }
            let segLen = (Int(b[i + 2]) << 8) | Int(b[i + 3])
            guard segLen >= 2 else { return nil }
            i += 2 + segLen
        }
        return nil
    }

    private static func probeSVG(_ b: [UInt8]) -> ImageDimensions? {
        let prefix = String(decoding: b.prefix(2048), as: UTF8.self)
        guard prefix.contains("<svg") else { return nil }
        if let vb = extractAttr("viewBox", from: prefix) {
            let nums = vb.split { $0.isWhitespace || $0 == "," }.compactMap { Double($0) }
            if nums.count == 4, nums[2] > 0, nums[3] > 0 {
                return ImageDimensions(width: Int(nums[2].rounded()), height: Int(nums[3].rounded()))
            }
        }
        return nil
    }

    private static func extractAttr(_ name: String, from text: String) -> String? {
        guard let range = text.range(of: "\(name)=\"") else { return nil }
        let rest = text[range.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }
}
