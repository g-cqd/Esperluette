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
        HTMLFlow {
            div(classes: .class(DocsTheme.docsSideGroup)) {
                p { Text(.navGuides) }.class(DocsTheme.docsSideLabel)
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
                    for doc in guides {
                        let target = GuideRoute(slug: doc.slug)
                        let active = route.isActive(target)
                        li {
                            a(href: route.href(target), classes: .class(DocsTheme.docsSideLink)) {
                                doc.frontMatter.title
                            }
                            .ariaCurrent(active ? .page : nil)
                        }
                    }
                }
            }
            div(classes: .class(DocsTheme.docsSideGroup)) {
                p { Text(.docsReference) }.class(DocsTheme.docsSideLabel)
                ul(classes: [DocsTheme.docsSideList, ThemeClasses.plainList]) {
                    li {
                        SiteNavLink(to: ArchitecturePage.self, classes: .class(DocsTheme.docsSideLink)) {
                            Text(.navArchitecture)
                        }
                    }
                    li {
                        SiteNavLink(to: MarkupShowcasePage.self, classes: .class(DocsTheme.docsSideLink)) {
                            "Markup Showcase"
                        }
                    }
                }
            }
        }
    }
}
