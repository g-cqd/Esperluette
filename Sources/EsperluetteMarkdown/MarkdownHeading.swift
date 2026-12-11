/// A heading extracted from rendered Markdown for Table of Contents and deep-link navigation.
public struct MarkdownHeading: Sendable, Hashable {
    public let level: Int
    public let title: String
    public let id: String

    public init(level: Int, title: String, id: String) {
        self.level = level
        self.title = title
        self.id = id
    }
}
