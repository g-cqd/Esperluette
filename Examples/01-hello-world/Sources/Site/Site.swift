internal import Esperluette

@main
struct HelloWorldSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Hello Esperluette",
            summary: "The simplest possible static site built with Esperluette.",
            host: "hello.example.com",
            styleSheet: ThemeStyleSheet.base
        )
    }

    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
    }
}

@Page("/")
struct HomePage {
    var metadata: PageMetadata {
        PageMetadata(
            title: "Hello Esperluette",
            description: "The simplest possible static site built with Esperluette."
        )
    }

    var body: some View {
        SiteShell {
            a("Hello Esperluette", href: "/")
        } content: {
            h1("Hello, world.")
            p(
                "This entire site is one Swift file — HTML5, CSS, sitemap.xml, robots.txt, llms.txt, and a Markdown twin included."
            )
            p {
                "Next step: explore "
                a("02-personal-card", href: "https://github.com/g-cqd/Esperluette")
                " to add multiple pages, @Environment routing, and typed AemiCSS styles."
            }
        }
    }
}
