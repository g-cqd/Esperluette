public import EsperluetteCore
public import EsperluetteHTML

/// Accessible `<nav aria-label="Breadcrumb">` automatically derived from `@Environment(\.route).ancestors`.
public struct SiteBreadcrumbs: View {
    @Environment(\.route) private var route
    @Environment(\.localeIdentifier) private var locale

    private let currentTitle: HTMLTextValue?
    private let homeTitle: HTMLTextValue?
    private let classes: ClassList

    public init(
        currentTitle: HTMLTextValue? = nil,
        homeTitle: HTMLTextValue? = nil,
        classes: ClassList = []
    ) {
        self.currentTitle = currentTitle
        self.homeTitle = homeTitle
        self.classes = classes
    }

    public var body: some View {
        let isFR = locale.languageCode == "fr"
        let resolvedHome: HTMLTextValue = homeTitle ?? .verbatim(isFR ? "Accueil" : "Home")
        let navLabel: HTMLTextValue = .verbatim(isFR ? "Fil d’Ariane" : "Breadcrumb")
        let ancestors = route.ancestors
        let needsRootCrumb = !route.isRoot && ancestors.first?.basePath != "/"

        return nav(classes: classes) {
            ol {
                if needsRootCrumb {
                    li { a(href: route.homeHref) { resolvedHome } }
                }
                for crumb in ancestors {
                    li {
                        a(href: crumb.path) {
                            if let title = crumb.title {
                                title
                            } else if crumb.basePath == "/" {
                                resolvedHome
                            } else {
                                crumb.basePath
                            }
                        }
                    }
                }
                if let currentTitle {
                    li {
                        span { currentTitle }.ariaCurrent(.page)
                    }
                }
            }
            .class(ThemeClasses.plainList)
        }
        .ariaLabel(navLabel)
    }
}
