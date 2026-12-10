/// Modern raster image format ordered for `<picture>` progressive enhancement (JXL -> AVIF -> WebP -> JPEG).
public enum ImageCodec: String, Sendable, Hashable {
    case jxl = "image/jxl"
    case avif = "image/avif"
    case webp = "image/webp"
    case jpeg = "image/jpeg"

    public var fileExtension: String {
        switch self {
            case .jxl: "jxl"
            case .avif: "avif"
            case .webp: "webp"
            case .jpeg: "jpg"
        }
    }
}

/// One typed `<source>` inside a `<picture>` element.
public struct PictureSource: Sendable, Hashable {
    public let mimeType: String
    public let srcset: String
    public let sizes: String?

    public init(mimeType: String, srcset: String, sizes: String? = nil) {
        self.mimeType = mimeType
        self.srcset = srcset
        self.sizes = sizes
    }

    public init(codec: ImageCodec, basePath: String, widths: [Int], sizes: String? = nil) {
        self.mimeType = codec.rawValue
        self.srcset = widths.map { "\(basePath)-\($0).\(codec.fileExtension) \($0)w" }.joined(separator: ", ")
        self.sizes = sizes
    }
}

/// Emits a semantic, W3C-valid `<picture>` element with modern codec `<source>` negotiation
/// (JXL, AVIF, WebP) and an `<img>` progressive JPEG fallback, usable inside Flow, Phrasing, and `<a>`.
public func picture(
    sources: [PictureSource],
    fallbackSrc: String,
    fallbackSrcset: String? = nil,
    sizes: String? = nil,
    alt: HTMLTextValue,
    width: Int,
    height: Int,
    classes: ClassList = ClassList(),
    imgClasses: ClassList = ClassList(),
    fetchPriority: String? = nil,
    lazy: Bool = false,
    lqip: Bool = false
) -> HTMLInteractiveSafe {
    var children: [HTMLTreeEntry] = sources.map { source in
        var attrs: [HTMLAttribute] = [
            .custom("type", source.mimeType),
            .custom("srcset", source.srcset)
        ]
        if let s = source.sizes ?? sizes {
            attrs.append(.custom("sizes", s))
        }
        return .element(tag: "source", isVoid: true, isAnchor: false, attributes: attrs, children: [])
    }

    var imgAttrs: [HTMLAttribute] = [
        .src(fallbackSrc),
        .alt(alt),
        .width(width),
        .height(height),
        .custom("decoding", "async")
    ]
    if let fallbackSrcset { imgAttrs.append(.custom("srcset", fallbackSrcset)) }
    if let sizes { imgAttrs.append(.custom("sizes", sizes)) }
    if let fetchPriority { imgAttrs.append(.custom("fetchpriority", fetchPriority)) }
    if lazy { imgAttrs.append(.custom("loading", "lazy")) }
    if !imgClasses.isEmpty { imgAttrs.append(.classes(imgClasses)) }

    children.append(.element(tag: "img", isVoid: true, isAnchor: false, attributes: imgAttrs, children: []))
    var picAttrs: [HTMLAttribute] = classes.isEmpty ? [] : [.classes(classes)]
    if lqip { picAttrs.append(.custom("data-lqip", "")) }
    return HTMLInteractiveSafe([
        .element(tag: "picture", isVoid: false, isAnchor: false, attributes: picAttrs, children: children)
    ])
}
