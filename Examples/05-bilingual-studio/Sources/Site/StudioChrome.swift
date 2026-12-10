internal import Esperluette

@StyleTokens("lede", "app-grid", "app-card", "app-meta", "studio-footer")
enum StudioTokens {}

enum StudioTheme {
    static var styleSheet: StyleSheet {
        ThemeStyleSheet.base
            + StyleSheet {
                Layer(.overrides) {
                    Rule(StudioTokens.lede) {
                        fontSize(1.125.rem)
                        color(ThemeVars.muted)
                        maxWidth(54.ch)
                        margin(.blockEnd, ThemeVars.space6)
                    }
                    Rule(StudioTokens.appGrid) {
                        display(.grid)
                        custom("grid-template-columns", "repeat(auto-fit,minmax(15rem,1fr))")
                        gap(ThemeVars.space4)
                        padding(.zero)
                        margin(.zero)
                    }
                    Rule(StudioTokens.appCard) {
                        padding(ThemeVars.space4)
                        border(1.px, .solid, ThemeVars.rule)
                        borderRadius(12.px)
                        Descendant(.element("h2")) {
                            margin(.blockStart, .zero)
                            margin(.blockEnd, 0.35.rem)
                            fontSize(1.125.rem)
                        }
                        Descendant(.element("p")) {
                            color(ThemeVars.muted)
                            margin(.zero)
                        }
                    }
                    Rule(StudioTokens.appMeta) {
                        fontSize(0.8125.rem)
                        color(ThemeVars.muted)
                        margin(.blockEnd, 0.35.rem)
                        fontVariantNumeric(.tabularNums)
                    }
                    Rule(StudioTokens.studioFooter) {
                        margin(.blockStart, ThemeVars.space7)
                        padding(.blockStart, ThemeVars.space4)
                        border(.blockStart, 1.px, .solid, ThemeVars.rule)
                        display(.flex)
                        flexWrap(.wrap)
                        justifyContent(.spaceBetween)
                        alignItems(.center)
                        gap(ThemeVars.space4)
                        fontSize(0.875.rem)
                        color(ThemeVars.muted)
                    }
                }
            }
    }
}

struct StudioHeader: View {
    @Environment(\.route) private var route

    var body: some View {
        HTMLFlow {
            SiteBrandLink(mode: .chevronBack, ariaLabel: "Atelier Nord", backLabel: .localized(.navBack)) {
                "Atelier Nord"
            }
            nav {
                a(href: route.href("/projects")) { Text(.navProjects) }
                    .ariaCurrent(route.isActive("/projects") ? .page : nil)
                a(href: route.href("/contact")) { Text(.navContact) }
                    .ariaCurrent(route.isActive("/contact") ? .page : nil)
            }
            .ariaLabel("Site")
        }
    }
}

struct StudioFooter: View {
    @Environment(\.route) private var route

    var body: some View {
        footer {
            div {
                a(href: route.href("/projects")) { Text(.navProjects) }
                " · "
                a(href: route.href("/contact")) { Text(.navContact) }
            }
            SiteLocaleSwitcher.englishFrench(frenchFlag: .franceNavy)
        }
        .class(StudioTokens.studioFooter)
    }
}
