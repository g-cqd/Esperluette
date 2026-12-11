internal import Esperluette

struct GuidesStore: SiteStore {
    static var provider: some DataProvider<[MarkdownDocument<GuideFrontMatter>]> {
        MarkdownDirectoryProvider<GuideFrontMatter>(directory: .custom("content/guides"))
            .sorted { $0.frontMatter.order < $1.frontMatter.order }
    }

    static var defaultValue: [MarkdownDocument<GuideFrontMatter>] { [] }
}
