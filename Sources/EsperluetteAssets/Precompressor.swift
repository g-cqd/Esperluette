internal import AemiDigest
internal import HTTPCore
internal import HTTPDeflate
internal import HTTPZstd

/// Precompressed variants generated alongside static text assets (HTML, CSS, SVG, JSON, XML).
public struct CompressedVariants: Sendable, Hashable {
    /// RFC 1952 gzip (`.gz`) via `AemiHTTP`'s `HTTPDeflate` (`DeflateLevel.best`).
    public let gzip: [UInt8]?
    /// RFC 8878 Zstandard (`.zst`) via `AemiHTTP`'s `HTTPZstd` (level 19 offline max).
    public let zstd: [UInt8]?
    /// RFC 7932 Brotli (`.br`) via `AemiHTTP`'s `BrotliCodec` (quality 11, Linux + macOS).
    public let brotli: [UInt8]?

    public init(gzip: [UInt8]?, zstd: [UInt8]?, brotli: [UInt8]?) {
        self.gzip = gzip
        self.zstd = zstd
        self.brotli = brotli
    }
}

/// Trained RFC 9842 (*Compression Dictionary Transport*) site-wide Zstandard dictionary artifact.
public struct SiteCompressionDictionary: Sendable, Hashable {
    /// Raw trained Zstd dictionary bytes (served with `Use-As-Dictionary`).
    public let rawBytes: [UInt8]
    /// 32-byte SHA-256 hash of `rawBytes` (required by RFC 9842 §5 `dcz` framing).
    public let sha256: [UInt8]
    /// Short hex hash prefix for immutable asset filenames.
    public let shortHex: String
    /// Spec-exact RFC 9842 `Use-As-Dictionary` header value (`match="/*", match-dest=("document")`).
    public let useAsDictionaryHeader: String

    public init(
        rawBytes: [UInt8],
        sha256: [UInt8],
        shortHex: String,
        useAsDictionaryHeader: String
    ) {
        self.rawBytes = rawBytes
        self.sha256 = sha256
        self.shortHex = shortHex
        self.useAsDictionaryHeader = useAsDictionaryHeader
    }
}

/// Static asset precompressor reusing `AemiHTTP`'s `HTTPDeflate`, `HTTPZstd`, and `HTTPCore.BrotliCodec`.
public enum Precompressor {
    /// Offline static compression profile.
    public enum Effort: Sendable, Hashable {
        /// Fast iteration builds (gzip `.balanced`, Zstd level 11, Brotli quality 6).
        case balanced
        /// Production static builds paid once offline (gzip `.best`, Zstd level 19, Brotli quality 11).
        case maximum
    }

    /// True when RFC 7932 Brotli precompression is available on this platform/build configuration.
    public static var isBrotliAvailable: Bool { BrotliCodec.isAvailable }

    /// Compresses `bytes`, discarding any variant that does not strictly beat the uncompressed size.
    public static func compress(
        _ bytes: [UInt8],
        minimumBytes: Int = 256,
        effort: Effort = .maximum
    ) -> CompressedVariants {
        guard bytes.count >= minimumBytes else {
            return CompressedVariants(gzip: nil, zstd: nil, brotli: nil)
        }
        let deflateLevel: DeflateLevel = effort == .maximum ? .best : .balanced
        let zstdLevel: Int = effort == .maximum ? 19 : 11
        let brotliQuality: Int = effort == .maximum ? 11 : 6

        let gzRaw = DeflateCodec.gzip(bytes, level: deflateLevel)
        let gz = gzRaw.count < bytes.count ? gzRaw : nil

        let zstRaw = try? Zstd.compress(bytes, level: zstdLevel)
        let zst = zstRaw.flatMap { $0.count < bytes.count ? $0 : nil }

        let brRaw = BrotliCodec.compress(bytes, quality: brotliQuality)
        let br = brRaw.flatMap { $0.count < bytes.count ? $0 : nil }

        return CompressedVariants(gzip: gz, zstd: zst, brotli: br)
    }

    /// Trains an RFC 9842 site-wide Zstandard shared dictionary from HTML page payloads using
    /// `HTTPZstd.ZstdDictionary.train`, returning `nil` if there are too few samples to train cleanly.
    public static func trainSiteDictionary(
        samples: [[UInt8]],
        capacity: Int = 16_384,
        matchPattern: String = "/*"
    ) -> SiteCompressionDictionary? {
        guard samples.count >= 5 else { return nil }
        guard let dict = try? ZstdDictionary.train(from: samples, capacity: capacity, level: 19) else {
            return nil
        }
        let raw = dict.bytes
        let sha = ContentDigest.sha256(raw)
        let hex = String(ContentDigest.sha256Hex(raw).prefix(10))
        let header =
            (try? CompressionDictionary.useAsDictionaryHeader(
                match: matchPattern,
                matchDest: ["document"],
                id: hex
            )) ?? "match=\"\(matchPattern)\""
        return SiteCompressionDictionary(
            rawBytes: raw,
            sha256: sha,
            shortHex: hex,
            useAsDictionaryHeader: header
        )
    }

    /// Compresses `bytes` against a trained ``SiteCompressionDictionary`` into an RFC 9842 §5
    /// `Content-Encoding: dcz` framed stream, returning `nil` if it does not strictly beat `bytes.count`.
    public static func compressDCZ(
        _ bytes: [UInt8],
        using siteDictionary: SiteCompressionDictionary,
        level: Int = 19
    ) -> [UInt8]? {
        guard let dict = try? ZstdDictionary(bytes: siteDictionary.rawBytes, level: level),
            let zstdPayload = try? dict.compress(bytes),
            let framed = CompressionDictionary.frameDCZ(
                zstdPayload: zstdPayload,
                dictionarySHA256: siteDictionary.sha256
            ),
            framed.count < bytes.count
        else {
            return nil
        }
        return framed
    }
}
