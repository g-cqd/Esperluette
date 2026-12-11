/// A strongly-typed Markdown file loaded by ``MarkdownDirectoryProvider`` with decoded
/// `FrontMatter`, extracted slug/date, Markdown body, and reading-time estimate.
public struct MarkdownDocument<FrontMatter: Sendable & Hashable>: Sendable, Hashable {
    public let fileName: String
    public let relativePath: String
    public let slug: String
    public let date: String?
    public let frontMatter: FrontMatter
    public let bodyMarkdown: String
    public let readingMinutes: Int
    public let draft: Bool

    public init(
        fileName: String,
        relativePath: String,
        slug: String,
        date: String?,
        frontMatter: FrontMatter,
        bodyMarkdown: String,
        readingMinutes: Int,
        draft: Bool = false
    ) {
        self.fileName = fileName
        self.relativePath = relativePath
        self.slug = slug
        self.date = date
        self.frontMatter = frontMatter
        self.bodyMarkdown = bodyMarkdown
        self.readingMinutes = readingMinutes
        self.draft = draft
    }
}
