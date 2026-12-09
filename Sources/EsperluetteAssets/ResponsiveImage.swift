public import EsperluetteCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Loading priority matching Google Modern Web Guidance (`optimize-image-priority`).
public enum ImagePriority: Sendable, Hashable {
    /// Largest Contentful Paint hero/thumbnail: `fetchpriority="high"`, never `loading="lazy"`.
    case lcp
    /// Standard below-the-fold image: `loading="lazy"` + `decoding="async"`.
    case belowFold
    /// Off-screen carousel/secondary item: `loading="lazy" decoding="async" fetchpriority="low"`.
    case low
}

/// Optimized multi-format variant set produced at build time for a single raster asset.
public struct ResponsiveImageSet: Sendable, Hashable {
    public let width: Int
    public let height: Int
    public let fallbackSrc: String
    public let avifSrcSet: String?
    public let webpSrcSet: String?
    public let sizes: String?

    public init(
        width: Int,
        height: Int,
        fallbackSrc: String,
        avifSrcSet: String? = nil,
        webpSrcSet: String? = nil,
        sizes: String? = nil
    ) {
        self.width = width
        self.height = height
        self.fallbackSrc = fallbackSrc
        self.avifSrcSet = avifSrcSet
        self.webpSrcSet = webpSrcSet
        self.sizes = sizes
    }
}

/// Zero-CLS `<picture>` / `<img>` view enforcing intrinsic `width`/`height`, next-gen AVIF/WebP
/// `<source>` elements, and MWG `fetchpriority`/`loading` rules.
public struct ResponsiveImage: HTMLPrimitive {
    public typealias Body = Never

    public let imageSet: ResponsiveImageSet
    public let alt: String
    public let priority: ImagePriority
    public let classes: [StyleToken]

    public init(
        _ imageSet: ResponsiveImageSet,
        alt: String,
        priority: ImagePriority = .belowFold,
        classes: [StyleToken] = []
    ) {
        self.imageSet = imageSet
        self.alt = alt
        self.priority = priority
        self.classes = classes
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let hasSources = imageSet.avifSrcSet != nil || imageSet.webpSrcSet != nil
        if hasSources {
            session.html.openTag("picture")
            if let avif = imageSet.avifSrcSet {
                emitSource(srcSet: avif, mime: "image/avif", into: &session)
            }
            if let webp = imageSet.webpSrcSet {
                emitSource(srcSet: webp, mime: "image/webp", into: &session)
            }
        }

        var attrs: [(String, String?)] = [
            ("src", imageSet.fallbackSrc),
            ("alt", alt),
            ("width", String(imageSet.width)),
            ("height", String(imageSet.height))
        ]
        switch priority {
            case .lcp:
                attrs.append(("fetchpriority", "high"))
                attrs.append(("decoding", "sync"))
            case .belowFold:
                attrs.append(("loading", "lazy"))
                attrs.append(("decoding", "async"))
            case .low:
                attrs.append(("loading", "lazy"))
                attrs.append(("decoding", "async"))
                attrs.append(("fetchpriority", "low"))
        }

        let img = Element("img", attributes: attrs, classes: classes)
        img.renderHTML(into: &session, scope: scope)
        if hasSources {
            session.html.closeTag("picture")
        }
        if !alt.isEmpty {
            session.markdown.append("![\(alt)](\(imageSet.fallbackSrc))\n\n")
        }
    }

    private func emitSource(srcSet: String, mime: String, into session: inout RenderSession) {
        var attrs: [(String, String?)] = [("srcset", srcSet), ("type", mime)]
        if let sizes = imageSet.sizes {
            attrs.append(("sizes", sizes))
        }
        session.html.element("source", attributes: attrs)
    }
}
