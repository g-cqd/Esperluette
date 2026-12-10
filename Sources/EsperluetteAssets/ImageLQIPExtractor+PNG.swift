internal import HTTPDeflate

extension ImageLQIPExtractor {
    /// Pure-Swift 8-bit non-interlaced PNG decoder (grayscale, RGB, gray+alpha, RGBA) using
    /// `AemiHTTP`'s bounded `DeflateCodec.decompress(..., format: .zlib, ...)` so PNG LQIP palette
    /// extraction works identically on Linux and macOS.
    static func decodePNG(_ bytes: [UInt8], maxDimension: Int = 24) -> ImagePixelGrid? {
        let sig: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard bytes.count >= 33, Array(bytes.prefix(8)) == sig else { return nil }

        var width = 0
        var height = 0
        var bitDepth = 0
        var colorType = 0
        var interlace = 0
        var idat: [UInt8] = []

        var offset = 8
        while offset + 12 <= bytes.count {
            let length = readUInt32BE(bytes, at: offset)
            let dataStart = offset + 8
            let dataEnd = dataStart + length
            guard dataEnd + 4 <= bytes.count else { break }
            let chunkType = String(decoding: bytes[(offset + 4) ..< dataStart], as: UTF8.self)
            if chunkType == "IHDR", length >= 13 {
                width = readUInt32BE(bytes, at: dataStart)
                height = readUInt32BE(bytes, at: dataStart + 4)
                bitDepth = Int(bytes[dataStart + 8])
                colorType = Int(bytes[dataStart + 9])
                interlace = Int(bytes[dataStart + 12])
            } else if chunkType == "IDAT" {
                idat.append(contentsOf: bytes[dataStart ..< dataEnd])
            } else if chunkType == "IEND" {
                break
            }
            offset = dataEnd + 4
        }

        guard width > 0, height > 0, width <= 8192, height <= 8192,
            bitDepth == 8, interlace == 0, !idat.isEmpty
        else { return nil }

        let bpp: Int
        switch colorType {
            case 0: bpp = 1
            case 2: bpp = 3
            case 4: bpp = 2
            case 6: bpp = 4
            default: return nil
        }

        let stride = width * bpp
        let rawSize = height * (stride + 1)
        guard rawSize <= 64 * 1024 * 1024,
            let raw = DeflateCodec.decompress(idat, format: .zlib, capacity: rawSize),
            raw.count == rawSize,
            let pixels = unfilterPNG(raw: raw, height: height, stride: stride, bpp: bpp)
        else { return nil }

        return downsampleToRGBA(
            raw: pixels,
            width: width,
            height: height,
            colorType: colorType,
            bpp: bpp,
            maxDimension: maxDimension
        )
    }

    private static func unfilterPNG(raw: [UInt8], height: Int, stride: Int, bpp: Int) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: height * stride)
        for y in 0 ..< height {
            let filter = raw[y * (stride + 1)]
            let srcRow = y * (stride + 1) + 1
            let dstRow = y * stride
            let prevRow = (y - 1) * stride
            for i in 0 ..< stride {
                let x = Int(raw[srcRow + i])
                let a = i >= bpp ? Int(out[dstRow + i - bpp]) : 0
                let b = y > 0 ? Int(out[prevRow + i]) : 0
                let c = (y > 0 && i >= bpp) ? Int(out[prevRow + i - bpp]) : 0
                let val: Int
                switch filter {
                    case 0: val = x
                    case 1: val = x &+ a
                    case 2: val = x &+ b
                    case 3: val = x &+ ((a + b) >> 1)
                    case 4: val = x &+ paeth(a: a, b: b, c: c)
                    default: return nil
                }
                out[dstRow + i] = UInt8(val & 0xFF)
            }
        }
        return out
    }

    private static func paeth(a: Int, b: Int, c: Int) -> Int {
        let p = a + b - c
        let pa = abs(p - a)
        let pb = abs(p - b)
        let pc = abs(p - c)
        if pa <= pb && pa <= pc { return a }
        return pb <= pc ? b : c
    }

    // swiftlint:disable:next function_parameter_count
    private static func downsampleToRGBA(
        raw: [UInt8],
        width: Int,
        height: Int,
        colorType: Int,
        bpp: Int,
        maxDimension: Int
    ) -> ImagePixelGrid? {
        let (outW, outH) = scaledDimensions(width: width, height: height, maxDimension: maxDimension)
        var rgba = [UInt8](repeating: 0, count: outW * outH * 4)
        for oy in 0 ..< outH {
            let sy = min(height - 1, (oy * height) / outH)
            for ox in 0 ..< outW {
                let sx = min(width - 1, (ox * width) / outW)
                let srcIdx = (sy * width + sx) * bpp
                let dstIdx = (oy * outW + ox) * 4
                let r: UInt8
                let g: UInt8
                let b: UInt8
                let a: UInt8
                switch colorType {
                    case 0: (r, g, b, a) = (raw[srcIdx], raw[srcIdx], raw[srcIdx], 255)
                    case 2: (r, g, b, a) = (raw[srcIdx], raw[srcIdx + 1], raw[srcIdx + 2], 255)
                    case 4: (r, g, b, a) = (raw[srcIdx], raw[srcIdx], raw[srcIdx], raw[srcIdx + 1])
                    default: (r, g, b, a) = (raw[srcIdx], raw[srcIdx + 1], raw[srcIdx + 2], raw[srcIdx + 3])
                }
                rgba[dstIdx] = r
                rgba[dstIdx + 1] = g
                rgba[dstIdx + 2] = b
                rgba[dstIdx + 3] = a
            }
        }
        return ImagePixelGrid(width: outW, height: outH, rgba: rgba)
    }

    private static func readUInt32BE(_ bytes: [UInt8], at offset: Int) -> Int {
        (Int(bytes[offset]) << 24) | (Int(bytes[offset + 1]) << 16) | (Int(bytes[offset + 2]) << 8)
            | Int(bytes[offset + 3])
    }
}
