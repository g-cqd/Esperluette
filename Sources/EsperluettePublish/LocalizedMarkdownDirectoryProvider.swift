public import EsperluetteCore

/// Multi-locale Markdown ``DataProvider`` loading locale-partitioned subdirectories
/// (e.g. `content/en/` + `content/fr/`) via ``MarkdownDirectoryProvider`` (`AemiFrontMatter`) and
/// pairing translated documents sharing the same slug.
public struct LocalizedMarkdownDirectoryProvider<FrontMatter: Decodable & Sendable & Hashable>: DataProvider {
    public typealias Value = [LocalizedMarkdownDocument<FrontMatter>]

    public let rootDirectory: SiteDirectory
    public let locales: [LocaleIdentifier]
    public let recursive: Bool
    public let includeDrafts: Bool?

    public init(
        rootDirectory: SiteDirectory = .content,
        locales: [LocaleIdentifier],
        recursive: Bool = false,
        includeDrafts: Bool? = nil
    ) {
        self.rootDirectory = rootDirectory
        self.locales = locales
        self.recursive = recursive
        self.includeDrafts = includeDrafts
    }

    public var cacheKey: String {
        let codes = locales.map(\.code).joined(separator: ",")
        return "localized-md:\(rootDirectory.relativePath):locales=\(codes):rec=\(recursive)"
    }

    public var watchedPaths: [String] {
        locales.map { rootDirectory.path($0.languageCode) }
    }

    public func load(in context: ProviderContext) async throws -> [LocalizedMarkdownDocument<FrontMatter>] {
        var byLocale: [(LocaleIdentifier, [MarkdownDocument<FrontMatter>])] = []
        var localesBySlug: [String: [LocaleIdentifier]] = [:]

        for locale in locales {
            let subDir = SiteDirectory.custom(rootDirectory.path(locale.languageCode))
            let provider = MarkdownDirectoryProvider<FrontMatter>(
                directory: subDir,
                recursive: recursive,
                includeDrafts: includeDrafts
            )
            let docs = try await provider.load(in: context)
            byLocale.append((locale, docs))
            for doc in docs {
                localesBySlug[doc.slug, default: []].append(locale)
            }
        }

        var result: [LocalizedMarkdownDocument<FrontMatter>] = []
        for (locale, docs) in byLocale {
            for doc in docs {
                result.append(
                    LocalizedMarkdownDocument(
                        locale: locale,
                        document: doc,
                        availableLocales: localesBySlug[doc.slug] ?? [locale]
                    )
                )
            }
        }
        return result
    }
}
