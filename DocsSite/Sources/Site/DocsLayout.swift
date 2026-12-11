internal import Esperluette

struct DocsLayout: View {
    let showSidebar: Bool
    let headings: [MarkdownHeading]
    let content: HTMLFlow

    init(
        showSidebar: Bool = true,
        headings: [MarkdownHeading] = [],
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.showSidebar = showSidebar
        self.headings = headings
        self.content = HTMLFlow(content())
    }

    var body: some View {
        let tocItems = headings.filter { $0.level == 2 || $0.level == 3 }
        SiteShell(stickyHeader: true) {
            DocsHeader()
        } content: {
            if showSidebar {
                div(classes: .class(DocsTheme.docsWorkspace)) {
                    aside(classes: .class(DocsTheme.docsSidebar)) {
                        DocsSidebar()
                    }
                    .ariaLabel(.localized(.docsMenu))
                    div(classes: .class(DocsTheme.docsCenter)) {
                        details(classes: .class(DocsTheme.docsDrawer)) {
                            summary { Text(.docsMenu) }
                            DocsSidebar(asLandmark: false)
                        }
                        if !tocItems.isEmpty {
                            details(classes: .class(DocsTheme.docsTocDrawer)) {
                                summary { Text(.docsOnThisPage) }
                                DocsTOC(headings: tocItems, asLandmark: false)
                            }
                        }
                        div(classes: .class(DocsTheme.docsMain)) {
                            content
                            DocsFooter()
                        }
                    }
                    if !tocItems.isEmpty {
                        aside(classes: .class(DocsTheme.docsTocRail)) {
                            DocsTOC(headings: tocItems)
                        }
                        .ariaLabel(.localized(.docsOnThisPage))
                    }
                }
            } else {
                div(classes: .class(DocsTheme.docsLanding)) {
                    content
                    DocsFooter()
                }
            }
        }
    }
}
