internal import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML
public import EsperluetteSVG

/// Official vector flag assets (exact `3:2` aspect ratio, pure closed fills with zero `<clipPath>`,
/// run through `EsperluetteSVG`'s `SVGOptimizer` for compact output).
public enum LocaleFlag: String, Sendable, Hashable, CaseIterable {
    /// United Kingdom Union Jack (`#012169`, `#fff`, `#c8102e`) with legally counterchanged St Patrick's saltire.
    case unitedKingdom
    /// French Republic 2020 Élysée / Naval Tricolore (`#002654`, `#fff`, `#ce1126`) — default French flag.
    case franceNavy
    /// French Republic DSFR Marianne Tricolore (`#000091`, `#fff`, `#e1000f`) — kept available as an Esperluette asset.
    case franceDSFR

    public static let france: Self = .franceNavy

    public var rawSVG: String {
        switch self {
            case .unitedKingdom:
                // swiftlint:disable:next line_length
                "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 60 40\" aria-hidden=\"true\"><path fill=\"#012169\" d=\"M0 0h60v40H0z\"/><path fill=\"#fff\" d=\"M0 0h7.21L60 35.19V40h-7.21L0 4.81zM60 0v4.81L7.21 40H0v-4.81L52.79 0z\"/><path fill=\"#c8102e\" d=\"M0 0l30 20h-4.81L0 3.2zM60 40L30 20h4.81L60 36.8zM60 0h-4.81L30 16.8V20zM0 40h4.81L30 23.2V20z\"/><path fill=\"#fff\" d=\"M23.33 0h13.34v40H23.33zM0 13.33h60v13.34H0z\"/><path fill=\"#c8102e\" d=\"M26 0h8v40h-8zM0 16h60v8H0z\"/></svg>"
            case .franceNavy:
                // swiftlint:disable:next line_length
                "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 30 20\" aria-hidden=\"true\"><path fill=\"#002654\" d=\"M0 0h10v20H0z\"/><path fill=\"#fff\" d=\"M10 0h10v20H10z\"/><path fill=\"#ce1126\" d=\"M20 0h10v20H20z\"/></svg>"
            case .franceDSFR:
                // swiftlint:disable:next line_length
                "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 30 20\" aria-hidden=\"true\"><path fill=\"#000091\" d=\"M0 0h10v20H0z\"/><path fill=\"#fff\" d=\"M10 0h10v20H10z\"/><path fill=\"#e1000f\" d=\"M20 0h10v20H20z\"/></svg>"
        }
    }

    /// Returns the SVG markup optimized via `EsperluetteSVG` (defaults to `.tight`).
    public func optimizedSVG(preset: SVGOptimizePreset = .tight) -> String {
        SVGOptimizer.optimizeDocument(rawSVG, options: .preset(preset)).output
    }

    /// Renders an inline decorative vector flag `<span>` carrying the optimized SVG.
    public func inlineView(preset: SVGOptimizePreset = .tight) -> HTMLInteractiveSafe {
        HTMLInteractiveSafe([
            .element(
                tag: "span",
                isVoid: false,
                isAnchor: false,
                attributes: [
                    .classes(.class(LocaleNavigationClasses.esFlag)),
                    .ariaHidden(true)
                ],
                children: [.rawHTML(optimizedSVG(preset: preset), markdownFallback: "")]
            )
        ])
    }
}

/// One language option inside ``SiteLocaleSwitcher``.
public struct SiteLocaleOption: Sendable, Hashable {
    public let locale: LocaleIdentifier
    public let label: String
    public let href: String
    public let flag: LocaleFlag

    public init(locale: LocaleIdentifier, label: String, href: String, flag: LocaleFlag) {
        self.locale = locale
        self.label = label
        self.href = href
        self.flag = flag
    }
}

/// Footer L7 borderless V1 squircle language switcher (`[🇬🇧 English] [🇫🇷 Français]`, zero JS).
/// Automatically derives current & alternate locale paths from `@Environment(\.route)` when no
/// explicit options are provided.
public struct SiteLocaleSwitcher: View {
    @Environment(\.route) private var route
    @Environment(\.localeIdentifier) private var locale

    private let explicitOptions: [SiteLocaleOption]?
    private let explicitAlternatePath: String?
    private let resolveFallback: (@Sendable (RouteContext, LocaleIdentifier) -> String)?
    private let frenchFlag: LocaleFlag

    public init(options: [SiteLocaleOption]) {
        self.explicitOptions = options
        self.explicitAlternatePath = nil
        self.resolveFallback = nil
        self.frenchFlag = .franceNavy
    }

    private init(
        alternatePath: String?,
        resolveFallback: (@Sendable (RouteContext, LocaleIdentifier) -> String)?,
        frenchFlag: LocaleFlag
    ) {
        self.explicitOptions = nil
        self.explicitAlternatePath = alternatePath
        self.resolveFallback = resolveFallback
        self.frenchFlag = frenchFlag
    }

    /// Zero-ceremony English / French switcher resolving current & alternate URLs from `@Environment(\.route)`.
    public static func englishFrench(
        alternatePath: String? = nil,
        frenchFlag: LocaleFlag = .franceNavy
    ) -> Self {
        Self(alternatePath: alternatePath, resolveFallback: nil, frenchFlag: frenchFlag)
    }

    /// Compile-time typed English / French switcher falling back to `fallback` on unlocalized pages.
    public static func englishFrench<Fallback: Page>(
        fallback: Fallback.Type,
        frenchFlag: LocaleFlag = .franceNavy
    ) -> Self {
        Self(
            alternatePath: nil,
            resolveFallback: { route, target in route.href(fallback, locale: target) },
            frenchFlag: frenchFlag
        )
    }

    /// Explicit English / French switcher overriding current & alternate URLs manually.
    public static func englishFrench(
        currentLocale: LocaleIdentifier,
        currentPath: String,
        alternatePath: String,
        frenchFlag: LocaleFlag = .franceNavy
    ) -> Self {
        let isFR = currentLocale.languageCode == "fr"
        return Self(options: [
            SiteLocaleOption(
                locale: .english,
                label: "English",
                href: isFR ? alternatePath : currentPath,
                flag: .unitedKingdom
            ),
            SiteLocaleOption(
                locale: .french,
                label: "Français",
                href: isFR ? currentPath : alternatePath,
                flag: frenchFlag
            )
        ])
    }

    public var body: some View {
        let activeCode = locale.languageCode
        let ariaLabel = activeCode == "fr" ? "Langue" : "Language"
        let isFR = activeCode == "fr"
        let enHref =
            explicitAlternatePath.map { isFR ? $0 : route.path }
            ?? route.alternatePath(for: .english)
            ?? resolveFallback?(route, .english)
            ?? route.homeHref(locale: .english)
        let frHref =
            explicitAlternatePath.map { isFR ? route.path : $0 }
            ?? route.alternatePath(for: .french)
            ?? resolveFallback?(route, .french)
            ?? route.homeHref(locale: .french)
        let resolvedOptions: [SiteLocaleOption] =
            explicitOptions ?? [
                SiteLocaleOption(locale: .english, label: "English", href: enHref, flag: .unitedKingdom),
                SiteLocaleOption(locale: .french, label: "Français", href: frHref, flag: frenchFlag)
            ]

        div {
            for option in resolvedOptions {
                if option.locale.languageCode == activeCode {
                    span {
                        option.flag.inlineView()
                        option.label
                    }
                    .class(LocaleNavigationClasses.esLocaleOpt)
                    .ariaCurrent(.true)
                } else {
                    a(href: option.href) {
                        option.flag.inlineView()
                        option.label
                    }
                    .class(LocaleNavigationClasses.esLocaleOpt)
                    .hreflang(option.locale)
                    .lang(option.locale)
                }
            }
        }
        .class(LocaleNavigationClasses.esLocaleSwitch)
        .role(.group)
        .ariaLabel(ariaLabel)
        .markdownSkip()
    }
}
