public import EsperluetteCore
internal import Foundation

/// Predefined-folder ``DataProvider`` loading `.md` files with YAML-style front matter into
/// strongly-typed ``MarkdownDocument`` values, automatically respecting `includeDrafts` and
/// registering the folder in `watchedPaths` for zero-recompile `esperluette dev`.
public struct MarkdownDirectoryProvider<FrontMatter: Decodable & Sendable & Hashable>: DataProvider {
    public typealias Value = [MarkdownDocument<FrontMatter>]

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
            guard let raw = String(data: data, encoding: .utf8) else {
                throw ProviderError.decodingFailed(source: relativePath, detail: "Invalid UTF-8")
            }
            return try Self.parse(
                fileName: fileName,
                relativePath: relativePath,
                raw: raw,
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
        raw: String,
        allowDrafts: Bool
    ) throws -> MarkdownDocument<FrontMatter>? {
        let (fields, body) = splitFrontMatter(raw)
        let base = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let (fileDate, slug) = ContentCollection.splitDatePrefix(base)
        let isDraft = (fields["draft"] as? Bool) ?? false
        if isDraft && !allowDrafts { return nil }

        let frontMatter: FrontMatter
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: fields)
            frontMatter = try JSONDecoder().decode(FrontMatter.self, from: jsonData)
        } catch {
            throw ProviderError.decodingFailed(source: relativePath, detail: String(describing: error))
        }

        let words = body.split { $0.isWhitespace || $0.isNewline }.count
        let readingMinutes = max(1, (words + 199) / 200)
        let date = (fields["date"] as? String) ?? fileDate
        return MarkdownDocument(
            fileName: fileName,
            relativePath: relativePath,
            slug: slug,
            date: date,
            frontMatter: frontMatter,
            bodyMarkdown: body,
            readingMinutes: readingMinutes,
            draft: isDraft
        )
    }

    private static func splitFrontMatter(_ raw: String) -> ([String: Any], String) {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else { return ([:], normalized) }
        let rest = normalized.dropFirst(4)
        guard let endRange = rest.range(of: "\n---") else { return ([:], normalized) }
        let fmBlock = String(rest[..<endRange.lowerBound])
        let body = String(rest[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)

        var fields: [String: Any] = [:]
        var activeListKey: String?
        var activeList: [String] = []

        func flushList() {
            if let key = activeListKey {
                fields[key] = activeList
                activeListKey = nil
                activeList = []
            }
        }

        for line in fmBlock.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            if trimmed.hasPrefix("- "), activeListKey != nil {
                activeList.append(unquote(String(trimmed.dropFirst(2))))
                continue
            }
            flushList()
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            let rawVal = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if rawVal.isEmpty {
                activeListKey = key
                activeList = []
            } else {
                fields[key] = parseScalarOrInlineList(rawVal)
            }
        }
        flushList()
        return (fields, body)
    }

    private static func parseScalarOrInlineList(_ rawVal: String) -> Any {
        if rawVal.hasPrefix("[") && rawVal.hasSuffix("]") {
            return rawVal.dropFirst().dropLast()
                .split(separator: ",")
                .map { unquote(String($0)) }
                .filter { !$0.isEmpty }
        }
        let lower = rawVal.lowercased()
        if lower == "true" { return true }
        if lower == "false" { return false }
        if let intVal = Int(rawVal), !rawVal.hasPrefix("\"") { return intVal }
        return unquote(rawVal)
    }

    private static func unquote(_ value: String) -> String {
        var cleaned = value.trimmingCharacters(in: .whitespaces)
        if (cleaned.hasPrefix("\"") && cleaned.hasSuffix("\""))
            || (cleaned.hasPrefix("'") && cleaned.hasSuffix("'")),
            cleaned.count >= 2
        {
            cleaned = String(cleaned.dropFirst().dropLast())
        }
        return cleaned
    }
}
