internal import EsperluetteAssets
internal import EsperluetteHTML
internal import Foundation

/// Resolves Markdown `![alt](asset:...)` and local `/assets/...` media references against a site's
/// filesystem root, probing intrinsic dimensions and emitting `<picture>` / `<video>` `<figure>` markup.
enum MarkdownMediaResolver {
    static func emitMedia(
        dest: String,
        alt: String,
        caption: String?,
        assetsRoot: String?,
        into writer: inout HTMLWriter
    ) {
        let isAssetDirective = dest.hasPrefix("asset:")
        let rawPath = isAssetDirective ? String(dest.dropFirst(6)) : dest
        let normalized = rawPath.hasPrefix("/") ? rawPath : "/\(rawPath)"

        guard let root = assetsRoot, isAssetDirective || dest.hasPrefix("/assets/") else {
            var attrs: [(String, String?)] = [("src", dest), ("alt", alt), ("loading", "lazy")]
            if let caption, !caption.isEmpty { attrs.append(("title", caption)) }
            writer.element("img", attributes: attrs)
            return
        }

        let fm = FileManager.default
        let diskBase = root + normalized
        let videoExts = [".1080p.webm", ".1080p.mp4", ".webm", ".mp4"]
        if videoExts.contains(where: { fm.fileExists(atPath: diskBase + $0) }) {
            emitVideoFigure(urlBase: normalized, diskBase: diskBase, alt: alt, caption: caption, into: &writer)
            return
        }

        let hasAvif = fm.fileExists(atPath: "\(diskBase).avif")
        let hasWebp = fm.fileExists(atPath: "\(diskBase).webp")
        let hasJpg = fm.fileExists(atPath: "\(diskBase).jpg")
        let hasPng = fm.fileExists(atPath: "\(diskBase).png")
        if hasAvif || hasWebp || hasJpg || hasPng {
            let fallbackExt = hasJpg ? "jpg" : (hasPng ? "png" : (hasWebp ? "webp" : "avif"))
            let probePath = hasWebp ? "\(diskBase).webp" : "\(diskBase).\(fallbackExt)"
            let dims = ImageProbe.dimensions(atPath: probePath)
            emitPictureFigure(
                urlBase: normalized,
                hasAvif: hasAvif,
                hasWebp: hasWebp,
                fallbackExt: fallbackExt,
                alt: alt,
                caption: caption,
                dims: dims,
                into: &writer
            )
            return
        }

        let dims = fm.fileExists(atPath: diskBase) ? ImageProbe.dimensions(atPath: diskBase) : nil
        let attrs = makeImgAttrs(src: normalized, alt: alt, dims: dims)
        if isAssetDirective || (caption != nil && !(caption?.isEmpty ?? true)) {
            emitFigure(caption: caption, into: &writer) { $0.element("img", attributes: attrs) }
        } else {
            writer.element("img", attributes: attrs)
        }
    }

    private static func makeImgAttrs(src: String, alt: String, dims: ImageDimensions?) -> [(String, String?)] {
        var out: [(String, String?)] = [("src", src), ("alt", alt)]
        if let dims {
            out.append(("width", "\(dims.width)"))
            out.append(("height", "\(dims.height)"))
        }
        out.append(("loading", "lazy"))
        return out
    }

    private static func emitFigure(
        caption: String?,
        into writer: inout HTMLWriter,
        body: (inout HTMLWriter) -> Void
    ) {
        writer.element("figure", attributes: [("class", "article-fig")]) { fig in
            body(&fig)
            if let caption, !caption.isEmpty {
                fig.element("figcaption") { $0.appendEscapedText(caption) }
            }
        }
    }

    private static func emitVideoFigure(
        urlBase: String,
        diskBase: String,
        alt: String,
        caption: String?,
        into writer: inout HTMLWriter
    ) {
        let fm = FileManager.default
        let suffix =
            (fm.fileExists(atPath: "\(diskBase).1080p.webm") || fm.fileExists(atPath: "\(diskBase).1080p.mp4"))
            ? ".1080p" : ""
        let videoAttrs: [(String, String?)] = [
            ("controls", nil), ("muted", nil), ("loop", nil), ("playsinline", nil),
            ("preload", "metadata"), ("aria-label", alt)
        ]
        let formats: [(ext: String, mime: String)] = [("webm", "video/webm"), ("mp4", "video/mp4")]
        emitFigure(caption: caption, into: &writer) { fig in
            fig.element("video", attributes: videoAttrs) { vid in
                for fmt in formats where fm.fileExists(atPath: "\(diskBase)\(suffix).\(fmt.ext)") {
                    vid.element("source", attributes: [("src", "\(urlBase)\(suffix).\(fmt.ext)"), ("type", fmt.mime)])
                }
            }
        }
    }

    // swiftlint:disable:next function_parameter_count
    private static func emitPictureFigure(
        urlBase: String,
        hasAvif: Bool,
        hasWebp: Bool,
        fallbackExt: String,
        alt: String,
        caption: String?,
        dims: ImageDimensions?,
        into writer: inout HTMLWriter
    ) {
        let imgAttrs = makeImgAttrs(src: "\(urlBase).\(fallbackExt)", alt: alt, dims: dims)
        emitFigure(caption: caption, into: &writer) { fig in
            fig.element("picture") { pic in
                if hasAvif {
                    pic.element("source", attributes: [("srcset", "\(urlBase).avif"), ("type", "image/avif")])
                }
                if hasWebp {
                    pic.element("source", attributes: [("srcset", "\(urlBase).webp"), ("type", "image/webp")])
                }
                pic.element("img", attributes: imgAttrs)
            }
        }
    }
}
