public import AemiCSS
public import EsperluetteAssets
public import EsperluetteCore
public import EsperluetteHTML
internal import Foundation

extension PictureSource {
    public static func jxl(_ srcset: String, sizes: String? = nil) -> Self {
        Self(mimeType: ImageCodec.jxl.rawValue, srcset: srcset, sizes: sizes)
    }

    public static func avif(_ srcset: String, sizes: String? = nil) -> Self {
        Self(mimeType: ImageCodec.avif.rawValue, srcset: srcset, sizes: sizes)
    }

    public static func webp(_ srcset: String, sizes: String? = nil) -> Self {
        Self(mimeType: ImageCodec.webp.rawValue, srcset: srcset, sizes: sizes)
    }
}

/// Low-Quality Image Placeholder (LQIP) rendered behind ``ResponsiveImage`` for zero-CLS,
/// zero-JS, strict-CSP progressive loading.
public enum LQIPPlaceholder: Sendable, Hashable {
    /// Generates a compact 3-shape Gaussian-blurred SVG placeholder from three hex palette tones.
    case threeShape(base: String, primary: String, secondary: String, width: Int = 32, height: Int = 32)
    /// Uses a pre-authored SVG document string.
    case svg(String)

    /// Returns the raw SVG markup for inline embedding or further optimization.
    public var svgMarkup: String {
        switch self {
            case .threeShape(let base, let primary, let secondary, let width, let height):
                LQIPGenerator.threeShapeSVG(
                    base: base,
                    primary: primary,
                    secondary: secondary,
                    width: width,
                    height: height
                )
            case .svg(let markup):
                markup
        }
    }

    /// Returns a compact `data:image/svg+xml;base64,...` URI safe to embed in `AemiCSS` `background-image`.
    public var dataURI: String {
        "data:image/svg+xml;base64,\(Data(svgMarkup.utf8).base64EncodedString())"
    }
}

/// Generates minimal 3-shape Gaussian-blurred SVG LQIP placeholders (typically ~260 bytes).
public enum LQIPGenerator {
    public static func threeShapeSVG(
        base: String,
        primary: String,
        secondary: String,
        width: Int = 32,
        height: Int = 32
    ) -> String {
        let w = max(1, width)
        let h = max(1, height)
        let cx1 = w / 2
        let cy1 = (h * 42) / 100
        let r1 = max(2, (min(w, h) * 34) / 100)
        let cx2 = w / 2
        let cy2 = (h * 92) / 100
        let rx2 = max(3, (w * 56) / 100)
        let ry2 = max(2, (h * 40) / 100)
        return """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(w) \(h)" preserveAspectRatio="none" aria-hidden="true">            <filter id="b"><feGaussianBlur stdDeviation="3"/></filter>            <rect width="100%" height="100%" fill="\(base)"/>            <g filter="url(#b)">            <circle cx="\(cx1)" cy="\(cy1)" r="\(r1)" fill="\(primary)"/>            <ellipse cx="\(cx2)" cy="\(cy2)" rx="\(rx2)" ry="\(ry2)" fill="\(secondary)"/>            </g></svg>
            """
    }
}

@CSSTokens("es-picture-frame", "es-picture-lqip", "es-picture", "es-picture-img")
public enum ResponsiveImageClasses {
    /// Component styles included in ``ThemeStyleSheet/base`` (pruned automatically when unused).
    public static var styleSheet: AemiCSS.StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(esPictureFrame) {
                    position(.relative)
                    display(.block)
                    overflow(.hidden)
                }
                Rule(esPictureLqip) {
                    position(.absolute)
                    inset(.all, .zero)
                    width(100.pct)
                    height(100.pct)
                    pointerEvents(.none)
                    Descendant(.element("svg")) {
                        display(.block)
                        width(100.pct)
                        height(100.pct)
                    }
                }
                Rule(esPicture) {
                    position(.relative)
                    display(.block)
                    overflow(.hidden)
                }
                Rule(esPictureImg) {
                    display(.block)
                    width(100.pct)
                    height(.auto)
                    custom("object-fit", "cover")
                }
            }
        }
    }
}

/// Progressive-enhancement `<picture>` composing ``picture(sources:fallbackSrc:fallbackSrcset:sizes:alt:width:height:classes:imgClasses:fetchPriority:lazy:lqip:)``
/// with an optional strict-CSP 3-shape blurred SVG LQIP backdrop and zero JS.
public struct ResponsiveImage: View {
    public struct Options: Sendable {
        public let sources: [PictureSource]
        public let loading: HTMLImageLoading?
        public let fetchPriority: HTMLFetchPriority?
        public let pictureClasses: ClassList
        public let imageClasses: ClassList
        public let lqip: LQIPPlaceholder?

        public init(
            sources: [PictureSource] = [],
            loading: HTMLImageLoading? = .lazy,
            fetchPriority: HTMLFetchPriority? = nil,
            classes: ClassList = ClassList(),
            imageClasses: ClassList = ClassList(),
            lqip: LQIPPlaceholder? = nil
        ) {
            self.sources = sources
            self.loading = loading
            self.fetchPriority = fetchPriority
            self.pictureClasses = classes
            self.imageClasses = imageClasses
            self.lqip = lqip
        }
    }

    public let src: String
    public let alt: HTMLTextValue
    public let width: Int
    public let height: Int
    public let options: Options

    public init(
        src: String,
        alt: HTMLTextValue,
        width: Int,
        height: Int,
        options: Options = Options()
    ) {
        self.src = src
        self.alt = alt
        self.width = width
        self.height = height
        self.options = options
    }

    public var body: some View {
        let pic = picture(
            sources: options.sources,
            fallbackSrc: src,
            alt: alt,
            width: width,
            height: height,
            classes: ClassList([.cssClass(ResponsiveImageClasses.esPicture)] + options.pictureClasses.entries),
            imgClasses: ClassList([.cssClass(ResponsiveImageClasses.esPictureImg)] + options.imageClasses.entries),
            fetchPriority: options.fetchPriority?.rawValue,
            lazy: options.loading == .lazy
        )
        guard let lqip = options.lqip else { return HTMLFlow(pic.entries) }
        let backdrop = HTMLTreeEntry.element(
            tag: "span",
            isVoid: false,
            isAnchor: false,
            attributes: [.classes(.class(ResponsiveImageClasses.esPictureLqip)), .ariaHidden(true)],
            children: [.rawHTML(lqip.svgMarkup, markdownFallback: "")]
        )
        return HTMLFlow([
            .element(
                tag: "span",
                isVoid: false,
                isAnchor: false,
                attributes: [.classes(.class(ResponsiveImageClasses.esPictureFrame))],
                children: [backdrop] + pic.entries
            )
        ])
    }
}

extension LQIPPlaceholder {
    /// Builds a 3-shape blurred SVG placeholder from an auto-extracted ``ImagePalette``.
    public static func threeShape(_ palette: ImagePalette, width: Int = 32, height: Int = 32) -> Self {
        .threeShape(
            base: palette.base,
            primary: palette.primary,
            secondary: palette.secondary,
            width: width,
            height: height
        )
    }

    /// Extracts an automatic 3-shape blurred SVG placeholder directly from a raster or SVG image on disk.
    public static func fromImage(atPath path: String, width: Int = 32, height: Int = 32) -> Self? {
        ImageLQIPExtractor.extractPalette(atPath: path)
            .map {
                .threeShape($0, width: width, height: height)
            }
    }
}

extension ProcessedImage {
    /// Renders this ``ProcessedImage`` as a ``ResponsiveImage`` with its transcoded modern-format
    /// `<source>` elements, intrinsic dimensions, and optional auto-extracted 3-shape LQIP backdrop.
    public func responsiveImage(
        alt: HTMLTextValue,
        sizes: String? = nil,
        loading: HTMLImageLoading? = .lazy,
        fetchPriority: HTMLFetchPriority? = nil,
        classes: ClassList = ClassList(),
        imageClasses: ClassList = ClassList(),
        includeLQIP: Bool = true
    ) -> ResponsiveImage {
        let sizedSources: [PictureSource] =
            if let sizes {
                sources.map { PictureSource(mimeType: $0.mimeType, srcset: $0.srcset, sizes: sizes) }
            } else {
                sources
            }
        let lqip = includeLQIP ? palette.map { LQIPPlaceholder.threeShape($0) } : nil
        return ResponsiveImage(
            src: fallbackSrc,
            alt: alt,
            width: width,
            height: height,
            options: ResponsiveImage.Options(
                sources: sizedSources,
                loading: loading,
                fetchPriority: fetchPriority,
                classes: classes,
                imageClasses: imageClasses,
                lqip: lqip
            )
        )
    }
}
