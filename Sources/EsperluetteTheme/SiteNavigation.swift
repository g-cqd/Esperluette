public import AemiCSS
internal import EsperluetteAssets
public import EsperluetteCore
public import EsperluetteHTML

/// Tunable subpage back-navigation behavior for the masthead brand slot.
public enum SiteBackLinkMode: Sendable, Hashable {
    /// Always display the site brand on every page.
    case none
    /// B3 Chevron: replace the brand on subpages with `‹ Back` (EN) / `‹ Retour` (FR).
    case chevronBack
    /// Replace the brand on subpages with `← Back` (EN) / `← Retour` (FR).
    case arrowBack
    /// Prepend a muted `‹` chevron before the brand on subpages.
    case chevronBrand
    /// Prepend a muted `←` arrow before the brand on subpages.
    case arrowBrand
    /// Replace the brand on subpages with `‹ Home` (EN) / `‹ Accueil` (FR).
    case chevronHome
}

/// Masthead brand slot that automatically turns into a back link on subpages according to `mode`.
/// Reads `@Environment(\.route)` and `@Environment(\.localeIdentifier)` so `homePath` defaults
/// automatically to the active locale's home route (`route.href("/")`).
public struct SiteBrandLink: View {
    @Environment(\.route) private var route
    @Environment(\.localeIdentifier) private var locale

    public let homePath: String?
    public let mode: SiteBackLinkMode
    public let brandClasses: ClassList
    public let brandAriaLabel: HTMLTextValue?
    public let backLabel: HTMLTextValue?
    public let homeLabel: HTMLTextValue?
    public let brand: HTMLInteractiveSafe

    public init(
        homePath: String? = nil,
        mode: SiteBackLinkMode = .chevronBack,
        classes: ClassList = .class(ThemeClasses.brand),
        ariaLabel: HTMLTextValue? = nil,
        backLabel: HTMLTextValue? = nil,
        homeLabel: HTMLTextValue? = nil,
        @HTMLInteractiveSafeBuilder brand: () -> [HTMLTreeEntry]
    ) {
        self.homePath = homePath
        self.mode = mode
        self.brandClasses = classes
        self.brandAriaLabel = ariaLabel
        self.backLabel = backLabel
        self.homeLabel = homeLabel
        self.brand = HTMLInteractiveSafe(brand())
    }

    public var body: some View {
        let targetHome = homePath ?? route.href("/")
        let isHome = route.isActive(targetHome) || mode == .none
        let isFR = locale.languageCode == "fr"

        if isHome {
            var node = a(href: targetHome, classes: brandClasses) { brand }
            if let brandAriaLabel { node = node.ariaLabel(brandAriaLabel) }
            return HTMLFlow(node.entries)
        }

        let resolvedBack: HTMLTextValue = backLabel ?? .verbatim(isFR ? "Retour" : "Back")
        let resolvedHome: HTMLTextValue = homeLabel ?? .verbatim(isFR ? "Accueil" : "Home")
        let backClasses: ClassList = [ThemeClasses.brand, LocaleNavigationClasses.esBack]
        switch mode {
            case .none:
                return HTMLFlow(a(href: targetHome, classes: brandClasses) { brand }.entries)
            case .chevronBack:
                return HTMLFlow(
                    a(href: targetHome, classes: backClasses) {
                        symbol("chevron.left")
                        resolvedBack
                    }
                    .entries
                )
            case .arrowBack:
                return HTMLFlow(
                    a(href: targetHome, classes: backClasses) {
                        symbol("arrow.left")
                        resolvedBack
                    }
                    .entries
                )
            case .chevronBrand:
                return HTMLFlow(
                    a(href: targetHome, classes: brandClasses) {
                        span { symbol("chevron.left") }.class(LocaleNavigationClasses.esBackIcon)
                        brand
                    }
                    .entries
                )
            case .arrowBrand:
                return HTMLFlow(
                    a(href: targetHome, classes: brandClasses) {
                        span { symbol("arrow.left") }.class(LocaleNavigationClasses.esBackIcon)
                        brand
                    }
                    .entries
                )
            case .chevronHome:
                return HTMLFlow(
                    a(href: targetHome, classes: backClasses) {
                        symbol("chevron.left")
                        resolvedHome
                    }
                    .entries
                )
        }
    }
}

/// Shared CSS classes and component styles for subpage back links and L7 footer locale switchers.
@CSSTokens("es-back", "es-back-icon", "es-locale-switch", "es-locale-opt", "es-flag")
public enum LocaleNavigationClasses {
    /// Component styles included in `ThemeStyleSheet.base`.
    public static var styleSheet: AemiCSS.StyleSheet {
        let fineHover = CSSMediaQuery.raw("(hover:hover) and (pointer:fine)")
        let reducedTransparency = CSSMediaQuery.raw("(prefers-reduced-transparency:reduce)")
        let reducedMotion = CSSMediaQuery.raw("(prefers-reduced-motion:reduce)")
        let activeBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 8.5, .transparent)
        let hoverBg: CSSColor = .colorMix(in: .oklab, .var(ThemeVars.fg), 5.5, .transparent)

        return StyleSheet {
            Layer(.components) {
                Rule(esBack) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(0.32.rem)
                    fontWeight(.regular)
                    color(ThemeVars.muted)
                    transition("color", 140.ms, .ease)
                    Hover { color(ThemeVars.fg) }
                    Descendant(.element("svg")) {
                        height(0.76.em)
                        width(.auto)
                        margin(.inlineStart, .zero)
                    }
                }
                Rule(esBackIcon) {
                    display(.inlineFlex)
                    alignItems(.center)
                    color(ThemeVars.muted)
                    margin(.inlineEnd, 0.25.rem)
                }
                Rule(esLocaleSwitch) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(2.px)
                    margin(.inlineEnd, -7.px)
                    Media(.print) { display(.none) }
                }
                Rule(esLocaleOpt) {
                    display(.inlineFlex)
                    alignItems(.center)
                    gap(5.px)
                    height(24.px)
                    padding(.inline, 7.px)
                    borderRadius(7.px)
                    fontSize(0.75.rem)
                    fontWeight(.medium)
                    lineHeight(.unitless(1))
                    color(ThemeVars.muted)
                    textDecoration(.none)
                    transition(
                        .item(property: "color", duration: 140.ms),
                        .item(property: "background-color", duration: 140.ms)
                    )
                    Supports(.supportsCornerShape(.squircle)) {
                        cornerShape(.squircle)
                        borderRadius(9.px)
                    }
                    Media(reducedMotion) { transitionNone() }
                    Qualifier(.attr("aria-current", equals: "true")) {
                        color(ThemeVars.fg)
                        background(activeBg)
                        Media(reducedTransparency) { background(ThemeVars.surface2) }
                    }
                    Media(fineHover) {
                        Hover {
                            color(ThemeVars.fg)
                            background(hoverBg)
                        }
                        Media(reducedTransparency) {
                            Hover { background(ThemeVars.surface2) }
                        }
                    }
                }
                Rule(esFlag) {
                    display(.inlineBlock)
                    width(15.px)
                    height(10.px)
                    borderRadius(2.px)
                    overflow(.hidden)
                    flexNone()
                    boxShadow("0 0 0 0.5px rgb(0 0 0/.14)")
                    Descendant(.element("svg")) {
                        display(.block)
                        width(100.pct)
                        height(100.pct)
                    }
                }
            }
        }
    }
}
