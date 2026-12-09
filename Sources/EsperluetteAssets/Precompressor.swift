internal import HTTPDeflate
internal import HTTPZstd

#if canImport(Compression)
    internal import Compression
#endif

/// Precompressed variants generated alongside static text assets (HTML, CSS, SVG, JSON, XML).
public struct CompressedVariants: Sendable, Hashable {
    /// RFC 1952 gzip (`.gz`) via `AemiHTTP`'s `HTTPDeflate`.
    public let gzip: [UInt8]?
    /// RFC 8878 Zstandard (`.zst`) via `AemiHTTP`'s `HTTPZstd`.
    public let zstd: [UInt8]?
    /// RFC 7932 Brotli (`.br`) when available on the host platform.
    public let brotli: [UInt8]?

    public init(gzip: [UInt8]?, zstd: [UInt8]?, brotli: [UInt8]?) {
        self.gzip = gzip
        self.zstd = zstd
        self.brotli = brotli
    }
}

/// Static asset precompressor reusing `AemiHTTP`'s `HTTPDeflate` and `HTTPZstd` directly.
public enum Precompressor {
    /// Compresses `bytes`, discarding any variant that does not strictly beat the uncompressed size.
    public static func compress(_ bytes: [UInt8], minimumBytes: Int = 256) -> CompressedVariants {
        guard bytes.count >= minimumBytes else {
            return CompressedVariants(gzip: nil, zstd: nil, brotli: nil)
        }
        let gzRaw = DeflateCodec.gzip(bytes, level: .balanced)
        let gz = gzRaw.count < bytes.count ? gzRaw : nil

        let zstRaw = try? Zstd.compress(bytes, level: 11)
        let zst = zstRaw.flatMap { $0.count < bytes.count ? $0 : nil }

        let brRaw = compressBrotli(bytes)
        let br = brRaw.flatMap { $0.count < bytes.count ? $0 : nil }

        return CompressedVariants(gzip: gz, zstd: zst, brotli: br)
    }

    private static func compressBrotli(_ input: [UInt8]) -> [UInt8]? {
        #if canImport(Compression)
            let capacity = input.count + (input.count / 2) + 64
            var destination = [UInt8](repeating: 0, count: capacity)
            let written: Int = input.withUnsafeBufferPointer { src in
                destination.withUnsafeMutableBufferPointer { dst in
                    guard let srcBase = src.baseAddress, let dstBase = dst.baseAddress else { return 0 }
                    return unsafe compression_encode_buffer(
                        dstBase,
                        dst.count,
                        srcBase,
                        src.count,
                        nil,
                        COMPRESSION_BROTLI
                    )
                }
            }
            guard written > 0, written < input.count else { return nil }
            destination.removeSubrange(written ..< destination.count)
            return destination
        #else
            return nil
        #endif
    }
}
