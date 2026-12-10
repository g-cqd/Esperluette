internal import AemiDigest
internal import AemiIO
public import EsperluetteHTML
internal import Foundation

/// Configuration for ``ImagePipeline/process(sourcePath:publicPrefix:outputDirectory:options:)``.
public struct ImagePipelineOptions: Sendable, Hashable {
    /// Target widths to emit (never upscales beyond the source image's intrinsic width).
    public var widths: [Int]
    /// Modern formats to attempt generating (in preferred `<picture>` source order).
    public var formats: [ImageCodec]
    /// Quality level (`1...100`) passed to image encoders.
    public var quality: Int
    /// Optional content-addressed cache directory (e.g. `.esperluette/cache/images`) to skip
    /// re-encoding unchanged images across builds.
    public var cacheDirectory: String?

    public init(
        widths: [Int] = [640, 1280],
        formats: [ImageCodec] = [.avif, .webp],
        quality: Int = 80,
        cacheDirectory: String? = nil
    ) {
        self.widths = widths
        self.formats = formats
        self.quality = min(100, max(1, quality))
        self.cacheDirectory = cacheDirectory
    }
}

/// Output of ``ImagePipeline``: content-hashed fallback path, intrinsic dimensions, responsive
/// modern-format `<picture>` sources, auto-extracted 3-shape LQIP palette, and emitted file paths.
public struct ProcessedImage: Sendable, Hashable {
    public let fallbackSrc: String
    public let width: Int
    public let height: Int
    public let sources: [PictureSource]
    public let palette: ImagePalette?
    public let emittedFiles: [String]

    public init(
        fallbackSrc: String,
        width: Int,
        height: Int,
        sources: [PictureSource],
        palette: ImagePalette?,
        emittedFiles: [String]
    ) {
        self.fallbackSrc = fallbackSrc
        self.width = width
        self.height = height
        self.sources = sources
        self.palette = palette
        self.emittedFiles = emittedFiles
    }
}

/// Build-time responsive image pipeline:
/// - Probes intrinsic dimensions (`ImageProbe`)
/// - Auto-extracts 3-shape LQIP palette (`ImageLQIPExtractor`)
/// - Emits a content-hashed fallback asset atomically
/// - Transcodes responsive widths in modern codecs (`.jxl`, `.avif`, `.webp`) when matching
///   CLI encoders (`cjxl`, `avifenc`, `cwebp`, `magick`) are available, caching outputs by SHA-256
///   and degrading gracefully when optional encoders are absent.
public enum ImagePipeline {
    public static func process(
        sourcePath: String,
        publicPrefix: String = "assets/img",
        outputDirectory: String,
        options: ImagePipelineOptions = ImagePipelineOptions()
    ) throws -> ProcessedImage {
        let sourceURL = URL(fileURLWithPath: sourcePath)
        let bytes = Array(try Data(contentsOf: sourceURL))
        let contentHash = ContentDigest.sha256Hex(bytes)
        let shortHex = String(contentHash.prefix(10))
        let stem = sanitizeSlug(sourceURL.deletingPathExtension().lastPathComponent)
        let ext = sourceURL.pathExtension.lowercased()
        let safeExt = ext.isEmpty ? "png" : ext
        let cleanPrefix = publicPrefix.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        let dims = ImageProbe.dimensions(atPath: sourcePath) ?? ImageDimensions(width: 1200, height: 630)
        let palette = ImageLQIPExtractor.extractPalette(atPath: sourcePath)

        let fallbackRel = "\(cleanPrefix)/\(stem).\(shortHex).\(safeExt)"
        let fallbackOut = URL(fileURLWithPath: outputDirectory).appendingPathComponent(fallbackRel).path
        try ensureParentDirectory(for: fallbackOut)
        try AtomicFile.replace(at: fallbackOut, with: bytes)

        var emitted = [fallbackRel]
        var pictureSources: [PictureSource] = []

        let isRaster = safeExt != "svg"
        if isRaster {
            let targetWidths = resolvedWidths(requested: options.widths, intrinsicWidth: dims.width)
            let orderedCodecs = orderedModernCodecs(options.formats)
            for codec in orderedCodecs {
                var descriptors: [String] = []
                for w in targetWidths {
                    let variantRel = "\(cleanPrefix)/\(stem)-\(w)w.\(shortHex).\(codec.fileExtension)"
                    let cacheKey = "\(contentHash)-\(w)w-q\(options.quality).\(codec.fileExtension)"
                    if let variantBytes = transcodeOrLoadCached(
                        sourcePath: sourcePath,
                        intrinsicWidth: dims.width,
                        targetWidth: w,
                        codec: codec,
                        quality: options.quality,
                        cacheDirectory: options.cacheDirectory,
                        cacheKey: cacheKey
                    ) {
                        let outPath = URL(fileURLWithPath: outputDirectory).appendingPathComponent(variantRel).path
                        try ensureParentDirectory(for: outPath)
                        try AtomicFile.replace(at: outPath, with: variantBytes)
                        emitted.append(variantRel)
                        descriptors.append("/\(variantRel) \(w)w")
                    }
                }
                if !descriptors.isEmpty {
                    pictureSources.append(
                        PictureSource(mimeType: codec.rawValue, srcset: descriptors.joined(separator: ", "))
                    )
                }
            }
        }

        return ProcessedImage(
            fallbackSrc: "/\(fallbackRel)",
            width: dims.width,
            height: dims.height,
            sources: pictureSources,
            palette: palette,
            emittedFiles: emitted
        )
    }

    static func resolvedWidths(requested: [Int], intrinsicWidth: Int) -> [Int] {
        var unique = Set<Int>()
        for w in requested where w > 0 && w <= intrinsicWidth {
            unique.insert(w)
        }
        if unique.isEmpty && intrinsicWidth > 0 {
            unique.insert(intrinsicWidth)
        }
        return unique.sorted()
    }

    private static func orderedModernCodecs(_ codecs: [ImageCodec]) -> [ImageCodec] {
        let priority: [ImageCodec] = [.jxl, .avif, .webp]
        return priority.filter { codecs.contains($0) }
    }

    // swiftlint:disable:next function_parameter_count
    private static func transcodeOrLoadCached(
        sourcePath: String,
        intrinsicWidth: Int,
        targetWidth: Int,
        codec: ImageCodec,
        quality: Int,
        cacheDirectory: String?,
        cacheKey: String
    ) -> [UInt8]? {
        if let cacheDirectory {
            let cachePath = URL(fileURLWithPath: cacheDirectory).appendingPathComponent(cacheKey).path
            if let data = try? Data(contentsOf: URL(fileURLWithPath: cachePath)) {
                return Array(data)
            }
        }
        guard
            let encoded = transcode(
                sourcePath: sourcePath,
                intrinsicWidth: intrinsicWidth,
                targetWidth: targetWidth,
                codec: codec,
                quality: quality
            )
        else {
            return nil
        }
        if let cacheDirectory {
            let cachePath = URL(fileURLWithPath: cacheDirectory).appendingPathComponent(cacheKey).path
            try? ensureParentDirectory(for: cachePath)
            try? AtomicFile.replace(at: cachePath, with: encoded)
        }
        return encoded
    }

    private static func transcode(
        sourcePath: String,
        intrinsicWidth: Int,
        targetWidth: Int,
        codec: ImageCodec,
        quality: Int
    ) -> [UInt8]? {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("esperluette-img-\(UUID().uuidString)")
        try? fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        let inputForEncode: String
        if targetWidth < intrinsicWidth {
            let resizedPath = tmpDir.appendingPathComponent("resized.png").path
            if resizeImage(from: sourcePath, to: resizedPath, width: targetWidth) {
                inputForEncode = resizedPath
            } else {
                inputForEncode = sourcePath
            }
        } else {
            inputForEncode = sourcePath
        }

        let outPath = tmpDir.appendingPathComponent("out.\(codec.fileExtension)").path
        let ok = encodeModernFormat(codec, input: inputForEncode, output: outPath, quality: quality)
        guard ok, let data = try? Data(contentsOf: URL(fileURLWithPath: outPath)), !data.isEmpty else {
            return nil
        }
        return Array(data)
    }

    private static func encodeModernFormat(
        _ codec: ImageCodec,
        input: String,
        output: String,
        quality: Int
    ) -> Bool {
        let primary: (tool: String, args: [String])
        switch codec {
            case .avif: primary = ("avifenc", ["-q", "\(quality)", input, output])
            case .webp: primary = ("cwebp", ["-quiet", "-q", "\(quality)", input, "-o", output])
            case .jxl: primary = ("cjxl", ["-q", "\(quality)", input, output])
            case .jpeg: return false
        }
        return runEncoder(primary.tool, args: primary.args)
            || runEncoder("magick", args: [input, "-quality", "\(quality)", output])
    }

    private static func resizeImage(from sourcePath: String, to destinationPath: String, width: Int) -> Bool {
        if runEncoder("magick", args: [sourcePath, "-resize", "\(width)x>", destinationPath]) {
            return true
        }
        #if os(macOS)
            return runEncoder(
                "/usr/bin/sips",
                args: ["--resampleWidth", "\(width)", "-s", "format", "png", sourcePath, "--out", destinationPath]
            )
        #else
            return false
        #endif
    }

    private static func runEncoder(_ tool: String, args: [String]) -> Bool {
        let executable: String
        let finalArgs: [String]
        if tool.hasPrefix("/") {
            guard FileManager.default.isExecutableFile(atPath: tool) else { return false }
            executable = tool
            finalArgs = args
        } else {
            guard let resolved = findInPATH(tool) else { return false }
            executable = resolved
            finalArgs = args
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = finalArgs
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func findInPATH(_ name: String) -> String? {
        let envPath = ProcessInfo.processInfo.environment["PATH"] ?? "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        let fm = FileManager.default
        for dir in envPath.split(separator: ":") {
            let candidate = "\(dir)/\(name)"
            if fm.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    private static func ensureParentDirectory(for filePath: String) throws {
        let dir = URL(fileURLWithPath: filePath).deletingLastPathComponent().path
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    }

    private static func sanitizeSlug(_ raw: String) -> String {
        let cleaned = String(
            raw.lowercased()
                .map { ch in
                    (ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == "_")) ? ch : "-"
                }
        )
        return cleaned.isEmpty ? "image" : cleaned
    }
}
