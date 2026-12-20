internal import Esperluette

@main
struct EsperluetteDocsSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Esperluette",
            summary: "Compile-time safe Swift 6.4 static site generator built on the Aemi stack.",
            host: DocsURLs.host,
            baseURL: DocsURLs.baseURL,
            locales: [.english, .french],
            styleSheet: DocsTheme.styleSheet
        ) {
            $0.hosting = .githubPages
            $0.urlStyle = .trailingSlash
            $0.agentDiscovery.enabled = true
            $0.features.optimizeSVGs = true
        }
    }

    @Stores
    var stores: [SiteStoreRegistration] {
        GuidesStore.self
    }

    @Routes
    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
        GuidesIndexPage()
            .children {
                Pages(from: GuidesStore.self) { doc in
                    GuideDetailPage(document: doc)
                }
            }
        ArchitecturePage()
        MarkupShowcasePage()
        NotFoundPage()
    }
}
