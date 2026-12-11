internal import Esperluette

struct GuideRoute: SiteRoute {
    let slug: String

    var routePath: String {
        RoutePath.join(GuidesIndexPage.routePath, slug)
    }
}
