public import EsperluetteCore

/// A locale-tagged ``MarkdownDocument`` loaded by ``LocalizedMarkdownDirectoryProvider`` together
/// with its peer locales sharing the same slug.
public struct LocalizedMarkdownDocument<FrontMatter: Sendable & Hashable>: Sendable, Hashable {
    public let locale: LocaleIdentifier
    public let document: MarkdownDocument<FrontMatter>
    public let availableLocales: [LocaleIdentifier]

    public init(
        locale: LocaleIdentifier,
        document: MarkdownDocument<FrontMatter>,
        availableLocales: [LocaleIdentifier]
    ) {
        self.locale = locale
        self.document = document
        self.availableLocales = availableLocales
    }

    public var slug: String { document.slug }
    public var date: String? { document.date }
    public var frontMatter: FrontMatter { document.frontMatter }
    public var bodyMarkdown: String { document.bodyMarkdown }
}
