internal import Esperluette

struct BlogHeader: View {
    @Environment(\.route) private var route

    var body: some View {
        HTMLFlow {
            a("Esperluette Journal", href: "/")
            nav {
                a("Posts", href: "/").ariaCurrent(route.isActive("/") ? .page : nil)
                a("RSS", href: "/feed.xml")
                a("Atom", href: "/atom.xml")
            }
            .ariaLabel("Journal navigation")
        }
    }
}

struct BlogFooter: View {
    var body: some View {
        footer {
            a("RSS 2.0", href: "/feed.xml")
            a("Atom 1.0", href: "/atom.xml")
            a("llms.txt", href: "/llms.txt")
        }
        .class(BlogTokens.siteFooter)
    }
}

struct PostSummaryList: View {
    let entries: [ContentEntry]

    var body: some View {
        ul {
            for entry in entries {
                li {
                    p("\(entry.date ?? "") · \(entry.readingMinutes) min read").class(BlogTokens.postMeta)
                    h2 { a(entry.title, href: entry.path) }
                    if !entry.summary.isEmpty {
                        p(entry.summary)
                    }
                    if !entry.tags.isEmpty {
                        div {
                            for tag in entry.tags {
                                a("#\(tag)", href: "/tags/\(tag)").class(BlogTokens.tagPill)
                            }
                        }
                        .class(BlogTokens.tagRow)
                    }
                }
                .class(BlogTokens.postItem)
            }
        }
        .class(BlogTokens.postList, ThemeClasses.plainList)
    }
}
