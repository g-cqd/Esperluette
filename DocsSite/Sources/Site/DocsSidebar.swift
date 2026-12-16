internal import Esperluette

struct DocsSidebar: View {
    @Environment(\.route) private var route
    @Store(GuidesStore.self) private var guides

    let asLandmark: Bool

    init(asLandmark: Bool = true) {
        self.asLandmark = asLandmark
    }

    var body: some View {
        if asLandmark {
            nav(classes: .class(DocsTheme.docsSidebarNav)) {
                sidebarGroups
            }
            .ariaLabel(.localized(.docsMenu))
        } else {
            div(classes: .class(DocsTheme.docsSidebarNav)) {
                sidebarGroups
            }
        }
    }

    private var sidebarGroups: HTMLFlow {
        let staticGuides = guides.filter { $0.frontMatter.order <= 6 }
        let ampersandGuides = guides.filter { $0.frontMatter.category == "Ampersand" }
        let benchmarkGuides = guides.filter { $0.frontMatter.order >= 10 }
        return HTMLFlow {
            div(classes: .class(DocsTheme.docsSideGroup)) {
                p("Static Sites").class(DocsTheme.docsSideLabel)
                ul(classes: [DocsTheme.docsSideList, ThemeClasses.plainList]) {
                    li {
                        SiteNavLink(
                            to: GuidesIndexPage.self,
                            matchSubtree: false,
                            classes: .class(DocsTheme.docsSideLink)
                        ) {
                            Text(.docsAllGuides)
                        }
                    }
                    for doc in staticGuides {
                        guideLink(doc)
                    }
                }
            }
            if !ampersandGuides.isEmpty {
                div(classes: .class(DocsTheme.docsSideGroup)) {
                    p("Ampersand Live UI").class(DocsTheme.docsSideLabel)
                    ul(classes: [DocsTheme.docsSideList, ThemeClasses.plainList]) {
                        for doc in ampersandGuides {
                            guideLink(doc)
                        }
                    }
                }
            }
            div(classes: .class(DocsTheme.docsSideGroup)) {
                p { Text(.docsReference) }.class(DocsTheme.docsSideLabel)
                ul(classes: [DocsTheme.docsSideList, ThemeClasses.plainList]) {
                    li {
                        SiteNavLink(to: MarkupShowcasePage.self, classes: .class(DocsTheme.docsSideLink)) {
                            "Components & Markup"
                        }
                    }
                    li {
                        SiteNavLink(to: ArchitecturePage.self, classes: .class(DocsTheme.docsSideLink)) {
                            Text(.navArchitecture)
                        }
                    }
                    for doc in benchmarkGuides {
                        guideLink(doc)
                    }
                }
            }
        }
    }

    private func guideLink(_ doc: MarkdownDocument<GuideFrontMatter>) -> HTMLListItems {
        let target = GuideRoute(slug: doc.slug)
        let active = route.isActive(target)
        return li {
            a(href: route.href(target), classes: .class(DocsTheme.docsSideLink)) {
                doc.frontMatter.title
            }
            .ariaCurrent(active ? .page : nil)
        }
    }
}
