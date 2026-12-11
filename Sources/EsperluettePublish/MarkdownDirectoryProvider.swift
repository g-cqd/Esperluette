internal import AemiFrontMatter
internal import AemiJSON
internal import AemiTOML
internal import AemiYAML
public import EsperluetteCore
internal import Foundation

/// Predefined-folder ``DataProvider`` loading `.md` files with YAML (`---`), TOML (`+++`), or
/// JSON (`{ ... }`) front matter via `AemiFrontMatter` into strongly-typed ``MarkdownDocument``
/// values, automatically respecting `includeDrafts` and registering the folder in `watchedPaths`.
public struct MarkdownDirectoryProvider<FrontMatter: Decodable & Sendable & Hashable>: DataProvider {
    public typealias Value = [MarkdownDocument<FrontMatter>]

    private struct FrontMatterMeta: Decodable {
        let draft: Bool?
        let date: String?
    }

    public let directory: SiteDirectory
    public let recursive: Bool
    public let includeDrafts: Bool?

    public init(
        directory: SiteDirectory = .posts,
        recursive: Bool = false,
        includeDrafts: Bool? = nil
    ) {
        self.directory = directory
        self.recursive = recursive
        self.includeDrafts = includeDrafts
    }

    public var cacheKey: String {
        "md-dir:\(directory.relativePath):rec=\(recursive):drafts=\(includeDrafts.map(String.init) ?? "ctx")"
    }

    public var watchedPaths: [String] { [directory.relativePath] }

    public func load(in context: ProviderContext) async throws -> [MarkdownDocument<FrontMatter>] {
        let allowDrafts = includeDrafts ?? context.includeDrafts
        let scanner = DirectoryProvider<MarkdownDocument<FrontMatter>>(
            directory: directory,
            fileExtension: "md",
            recursive: recursive
        ) { fileName, relativePath, data in
            try Self.parse(
                fileName: fileName,
                relativePath: relativePath,
                bytes: Array(data),
                allowDrafts: allowDrafts
            )
        }
        let docs = try await scanner.load(in: context)
        return docs.sorted { lhs, rhs in
            let ld = lhs.date ?? ""
            let rd = rhs.date ?? ""
            if ld != rd { return ld > rd }
            return lhs.slug < rhs.slug
        }
    }

    private static func parse(
        fileName: String,
        relativePath: String,
        bytes: [UInt8],
        allowDrafts: Bool
    ) throws -> MarkdownDocument<FrontMatter>? {
        let base = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let (fileDate, slug) = ContentCollection.splitDatePrefix(base)

        let body: String
        let frontMatter: FrontMatter
        let meta: FrontMatterMeta

        if let located = AemiFrontMatter.FrontMatter(in: bytes) {
            let reading: AemiFrontMatter.FrontMatter.Reading
            do {
                reading = try located.read(from: bytes)
            } catch {
                throw ProviderError.decodingFailed(source: relativePath, detail: String(describing: error))
            }
            guard let fmValue = reading.value else {
                throw ProviderError.decodingFailed(source: relativePath, detail: "Malformed front matter")
            }
            frontMatter = try decode(FrontMatter.self, from: fmValue, source: relativePath)
            meta =
                (try? decode(FrontMatterMeta.self, from: fmValue, source: relativePath))
                ?? FrontMatterMeta(draft: nil, date: nil)
            let bodySlice = located.bodyStart < bytes.count ? Array(bytes[located.bodyStart...]) : []
            body = try ProviderDecoder.utf8(from: bodySlice, source: relativePath)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            frontMatter = try decodeEmpty(FrontMatter.self, source: relativePath)
            meta = FrontMatterMeta(draft: nil, date: nil)
            body = try ProviderDecoder.utf8(from: bytes, source: relativePath)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let isDraft = meta.draft ?? false
        if isDraft && !allowDrafts { return nil }

        let words = body.split { $0.isWhitespace || $0.isNewline }.count
        let readingMinutes = max(1, (words + 199) / 200)
        return MarkdownDocument(
            fileName: fileName,
            relativePath: relativePath,
            slug: slug,
            date: meta.date ?? fileDate,
            frontMatter: frontMatter,
            bodyMarkdown: body,
            readingMinutes: readingMinutes,
            draft: isDraft
        )
    }

    private static func decode<T: Decodable>(
        _ type: T.Type,
        from value: AemiFrontMatter.FrontMatter.Value,
        source: String
    ) throws -> T {
        do {
            switch value {
                case .yaml(let doc):
                    return try YAMLDecoder().decode(type, from: doc)
                case .toml(let doc):
                    return try TOMLDecoder().decode(type, from: doc)
                case .json(let jsonValue):
                    return try AemiJSON.JSONDecoder().decode(type, from: jsonValue)
            }
        } catch {
            throw ProviderError.decodingFailed(source: source, detail: String(describing: error))
        }
    }

    private static func decodeEmpty<T: Decodable>(_ type: T.Type, source: String) throws -> T {
        do {
            return try AemiJSON.JSONDecoder().decode(type, from: JSONValue.object([:]))
        } catch {
            throw ProviderError.decodingFailed(source: source, detail: String(describing: error))
        }
    }
}
