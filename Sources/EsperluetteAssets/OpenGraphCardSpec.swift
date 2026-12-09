/// Weighted color slice rendered as a rounded capsule bar inside an OpenGraph card.
public struct OpenGraphAccentSegment: Sendable, Hashable {
    public let color: String
    public let share: Double

    public init(color: String, share: Double) {
        self.color = color
        self.share = share
    }
}

/// Masthead branding rendered at the top of an OpenGraph card.
public struct OpenGraphBrand: Sendable, Hashable {
    public let bold: String
    public let light: String?
    public let host: String

    public init(bold: String, light: String? = nil, host: String) {
        self.bold = bold
        self.light = light
        self.host = host
    }
}

/// Optional visual embellishments for an ``OpenGraphCardSpec`` (icons, activity wave, accent capsule, hero mode).
public struct OpenGraphCardStyle: Sendable, Hashable {
    public var footerTrailing: String?
    public var iconPath: String?
    public var showcaseIcons: [String]
    public var accentSegments: [OpenGraphAccentSegment]
    public var activitySeries: [Int]
    public var brandHeroMode: Bool

    public init(
        footerTrailing: String? = nil,
        iconPath: String? = nil,
        showcaseIcons: [String] = [],
        accentSegments: [OpenGraphAccentSegment] = [],
        activitySeries: [Int] = [],
        brandHeroMode: Bool = false
    ) {
        self.footerTrailing = footerTrailing
        self.iconPath = iconPath
        self.showcaseIcons = showcaseIcons
        self.accentSegments = accentSegments
        self.activitySeries = activitySeries
        self.brandHeroMode = brandHeroMode
    }
}

/// Declarative specification for a dynamically generated `1200x630` OpenGraph card.
public struct OpenGraphCardSpec: Sendable, Hashable {
    public let outputPath: String
    public let brand: OpenGraphBrand
    public let eyebrow: String?
    public let title: String
    public let subtitle: String
    public let footer: String
    public let style: OpenGraphCardStyle

    public var footerTrailing: String? { style.footerTrailing }
    public var iconPath: String? { style.iconPath }
    public var showcaseIcons: [String] { style.showcaseIcons }
    public var accentSegments: [OpenGraphAccentSegment] { style.accentSegments }
    public var activitySeries: [Int] { style.activitySeries }
    public var brandHeroMode: Bool { style.brandHeroMode }

    public init(
        outputPath: String,
        brand: OpenGraphBrand,
        eyebrow: String? = nil,
        title: String,
        subtitle: String,
        footer: String,
        iconPath: String? = nil,
        accentSegments: [OpenGraphAccentSegment] = [],
        style: OpenGraphCardStyle = OpenGraphCardStyle()
    ) {
        self.outputPath = outputPath
        self.brand = brand
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.footer = footer
        var merged = style
        if let iconPath { merged.iconPath = iconPath }
        if !accentSegments.isEmpty { merged.accentSegments = accentSegments }
        self.style = merged
    }
}

/// Errors thrown by ``OpenGraphGenerator``.
public enum OpenGraphError: Error, Sendable, Equatable {
    case rasterizerNotFound
    case rasterizeFailed(outputPath: String, exitCode: Int32, stderr: String)
    case ioFailed(String)
}
