internal import AemiColor
internal import Foundation

#if canImport(CoreGraphics) && canImport(ImageIO)
    internal import CoreGraphics
    internal import ImageIO
#endif

/// Three spatially-anchored hex palette tones extracted from an image for 3-shape SVG LQIP backdrops.
public struct ImagePalette: Sendable, Hashable {
    public var base: String
    public var primary: String
    public var secondary: String

    public init(base: String, primary: String, secondary: String) {
        self.base = base
        self.primary = primary
        self.secondary = secondary
    }
}

/// Compact RGBA8 pixel grid used for deterministic cross-platform palette extraction.
public struct ImagePixelGrid: Sendable, Hashable {
    public let width: Int
    public let height: Int
    public let rgba: [UInt8]

    public init?(width: Int, height: Int, rgba: [UInt8]) {
        guard width > 0, height > 0, rgba.count == width * height * 4 else { return nil }
        self.width = width
        self.height = height
        self.rgba = rgba
    }
}

/// Extracts three spatially-anchored hex tones (`base`, `primary`, `secondary`) from raster
/// images (PNG via pure-Swift zlib/filter decoder on all platforms, JPEG/WebP/HEIC via
/// `ImageIO` on Apple platforms) or SVG color attributes for automatic 3-shape LQIP generation.
public enum ImageLQIPExtractor {
    public static func extractPalette(atPath path: String) -> ImagePalette? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        let bytes = Array(data)
        if let palette = extractFromSVG(bytes) { return palette }
        if let grid = decodePNG(bytes, maxDimension: 24) {
            return extractPalette(from: grid)
        }
        #if canImport(CoreGraphics) && canImport(ImageIO)
            if let grid = decodeViaImageIO(path: path, maxDimension: 24) {
                return extractPalette(from: grid)
            }
        #endif
        return nil
    }

    public static func extractPalette(from grid: ImagePixelGrid) -> ImagePalette {
        // Uses perceptual OKLab spatial quantization + deterministic k-means++ fallback
        // (`AemiColor.ColorQuantizer`), eliminating Brasseur (2007) gamma-space darkening error.
        let palette = ColorQuantizer.spatialPalette(rgba: grid.rgba, width: grid.width, height: grid.height)
        return ImagePalette(
            base: hexString(rgbToTuple(palette.base)),
            primary: hexString(rgbToTuple(palette.primary)),
            secondary: hexString(rgbToTuple(palette.secondary))
        )
    }

    private static func rgbToTuple(_ rgb: RGB) -> (Int, Int, Int) {
        (
            Int((min(max(rgb.red, 0.0), 1.0) * 255.0).rounded()),
            Int((min(max(rgb.green, 0.0), 1.0) * 255.0).rounded()),
            Int((min(max(rgb.blue, 0.0), 1.0) * 255.0).rounded())
        )
    }

    static func scaledDimensions(width: Int, height: Int, maxDimension: Int) -> (Int, Int) {
        let scale = max(1.0, Double(max(width, height)) / Double(max(1, maxDimension)))
        return (
            max(1, Int((Double(width) / scale).rounded())),
            max(1, Int((Double(height) / scale).rounded()))
        )
    }

    private static func hexString(_ rgb: (Int, Int, Int)) -> String {
        let hex = Array("0123456789abcdef")
        let channels = [rgb.0, rgb.1, rgb.2].map { min(255, max(0, $0)) }
        var chars: [Character] = ["#"]
        for c in channels {
            chars.append(hex[c >> 4])
            chars.append(hex[c & 0x0F])
        }
        return String(chars)
    }

    static func extractFromSVG(_ bytes: [UInt8]) -> ImagePalette? {
        let head = String(decoding: bytes.prefix(256), as: UTF8.self).lowercased()
        guard head.contains("<svg") else { return nil }
        let text = String(decoding: bytes, as: UTF8.self)
        var colors: [String] = []
        var idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "#" {
                let start = text.index(after: idx)
                var end = start
                var count = 0
                while end < text.endIndex, count < 6, text[end].isHexDigit {
                    end = text.index(after: end)
                    count += 1
                }
                if count == 6 || count == 3 {
                    let raw = String(text[start ..< end]).lowercased()
                    let expanded = count == 3 ? ("#" + raw.map { "\($0)\($0)" }.joined()) : "#\(raw)"
                    if !colors.contains(expanded) { colors.append(expanded) }
                    idx = end
                    continue
                }
            }
            idx = text.index(after: idx)
        }
        guard let first = colors.first else { return nil }
        let second = colors.count > 1 ? colors[1] : first
        let third = colors.count > 2 ? colors[2] : second
        return ImagePalette(base: first, primary: second, secondary: third)
    }

    #if canImport(CoreGraphics) && canImport(ImageIO)
        private static func decodeViaImageIO(path: String, maxDimension: Int) -> ImagePixelGrid? {
            let url = URL(fileURLWithPath: path)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
                cgImage.width > 0, cgImage.height > 0
            else { return nil }
            let (outW, outH) = scaledDimensions(
                width: cgImage.width,
                height: cgImage.height,
                maxDimension: maxDimension
            )
            var rgba = [UInt8](repeating: 0, count: outW * outH * 4)
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            let drawn = rgba.withUnsafeMutableBytes { buf -> Bool in
                guard let base = buf.baseAddress,
                    let ctx = unsafe CGContext(
                        data: base,
                        width: outW,
                        height: outH,
                        bitsPerComponent: 8,
                        bytesPerRow: outW * 4,
                        space: colorSpace,
                        bitmapInfo: bitmapInfo
                    )
                else { return false }
                ctx.interpolationQuality = .low
                ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: outW, height: outH))
                return true
            }
            guard drawn else { return nil }
            return ImagePixelGrid(width: outW, height: outH, rgba: rgba)
        }
    #endif
}
