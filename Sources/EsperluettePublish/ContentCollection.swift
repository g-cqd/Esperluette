public import EsperluetteCore
internal import Foundation

/// A single Markdown document loaded by ``ContentCollection`` with parsed YAML-style front matter,
/// derived slug/date, reading-time estimate, and body text.
public struct ContentEntry: Sendable, Hashable {
    public struct Header: Sendable, Hashable {
        public let title: String
        public let summary: String
        public let date: String?
        public let tags: [String]
        public let draft: Bool
        public let locale: LocaleIdentifier?
        public let fields: [String: String]

        public init(
            title: String,
            summary: String = "",
            date: String? = nil,
            tags: [String] = [],
            draft: Bool = false,
            locale: LocaleIdentifier? = nil,
            fields: [String: String] = [:]
        ) {
            self.title = title
            self.summary = summary
            self.date = date
            self.tags = tags
            self.draft = draft
            self.locale = locale
            self.fields = fields
        }
    }

    public let slug: String
    public let path: String
    public let header: Header
    public let bodyMarkdown: String
    public let readingMinutes: Int

    public var title: String { header.title }
    public var summary: String { header.summary }
    public var date: String? { header.date }
    public var tags: [String] { header.tags }
    public var draft: Bool { header.draft }
    public var locale: LocaleIdentifier? { header.locale }
    public var fields: [String: String] { header.fields }

    public init(slug: String, path: String, header: Header, bodyMarkdown: String, readingMinutes: Int) {
        self.slug = slug
        self.path = path
        self.header = header
        self.bodyMarkdown = bodyMarkdown
        self.readingMinutes = readingMinutes
    }

    /// Converts this entry into a ``FeedItem`` for RSS 2.0 / Atom 1.0 feed generation.
    public func feedItem(baseURL: String) -> FeedItem {
        FeedItem(
            title: title,
            url: "\(baseURL)\(path)",
            summary: summary,
            publishedDate: date,
            tags: tags
        )
    }
}

/// Astro/Hugo-inspired static content collection for loading, sorting, filtering, and routing
/// directories of Markdown files with front matter (`YYYY-MM-DD-slug.md` or `slug.md`).
public struct ContentCollection: Sendable, Hashable {
    public let entries: [ContentEntry]

    public init(entries: [ContentEntry]) {
        self.entries = entries
    }

    /// Loads all `.md` files from `relativeDirectory` (relative to `context.rootDirectory`),
    /// sorted newest-first by `date` (then lexicographically by `slug`).
    public static func load(
        from relativeDirectory: String,
        in context: SiteBuildContext,
        routePrefix: String = "/",
        includeDrafts: Bool? = nil
    ) throws -> ContentCollection {
        let allowDrafts = includeDrafts ?? context.includeDrafts
        let dirPath = context.path(relativeDirectory)
        return try context.cache.load(ContentCollection.self, key: "\(dirPath)|\(routePrefix)|\(allowDrafts)") {
            let fm = FileManager.default
            guard fm.fileExists(atPath: dirPath) else { return ContentCollection(entries: []) }
            let files = try fm.contentsOfDirectory(atPath: dirPath)
                .filter { $0.hasSuffix(".md") }
                .sorted()

            var loaded: [ContentEntry] = []
            for file in files {
                let raw = try String(contentsOfFile: "\(dirPath)/\(file)", encoding: .utf8)
                let entry = parseFile(filename: file, raw: raw, routePrefix: routePrefix)
                if entry.draft && !allowDrafts { continue }
                loaded.append(entry)
            }
            loaded.sort { lhs, rhs in
                let ld = lhs.date ?? ""
                let rd = rhs.date ?? ""
                if ld != rd { return ld > rd }
                return lhs.slug < rhs.slug
            }
            return ContentCollection(entries: loaded)
        }
    }

    /// Maps every entry into a ``SitePageEntry`` ready to return from `@SiteRouteBuilder`.
    public func pages<P: Page>(
        in context: SiteBuildContext,
        section: PageSection = .posts,
        make: (ContentEntry) -> P
    ) -> [SitePageEntry] {
        entries.map { entry in
            let loc = entry.locale ?? context.configuration.defaultLocale
            let route = context.route(entry.path, locale: loc)
            return SitePageEntry(make(entry), route: route, section: section, lastModified: entry.date)
        }
    }

    /// Converts all entries into ``FeedItem`` values for ``SiteArtifact/rssFeed(path:items:)``.
    public func feedItems(baseURL: String) -> [FeedItem] {
        entries.map { $0.feedItem(baseURL: baseURL) }
    }

    /// Groups entries by tag (sorted alphabetically by tag name).
    public func groupedByTag() -> [(tag: String, entries: [ContentEntry])] {
        var map: [String: [ContentEntry]] = [:]
        for entry in entries {
            for tag in entry.tags { map[tag, default: []].append(entry) }
        }
        return map.keys.sorted().map { ($0, map[$0] ?? []) }
    }

    /// Splits entries into 1-indexed ``ContentPage`` slices with `previousPath` and `nextPath` links.
    public func paginated(
        perPage: Int,
        firstPagePath: String = "/",
        pagePathPrefix: String = "/page"
    ) -> [ContentPage] {
        let size = max(1, perPage)
        let cleanPrefix =
            pagePathPrefix.hasSuffix("/") ? String(pagePathPrefix.dropLast()) : pagePathPrefix
        guard !entries.isEmpty else {
            return [
                ContentPage(
                    pageNumber: 1,
                    totalPages: 1,
                    entries: [],
                    path: firstPagePath,
                    previousPath: nil,
                    nextPath: nil
                )
            ]
        }
        let total = (entries.count + size - 1) / size
        func pageURL(_ n: Int) -> String { n == 1 ? firstPagePath : "\(cleanPrefix)/\(n)" }
        return (1 ... total)
            .map { page in
                let start = (page - 1) * size
                let end = min(start + size, entries.count)
                return ContentPage(
                    pageNumber: page,
                    totalPages: total,
                    entries: Array(entries[start ..< end]),
                    path: pageURL(page),
                    previousPath: page > 1 ? pageURL(page - 1) : nil,
                    nextPath: page < total ? pageURL(page + 1) : nil
                )
            }
    }

    /// Loads per-locale Markdown subdirectories (`<relativeDirectory>/<lang>/*.md`) into a
    /// ``LocalizedContentCollection`` with locale-prefixed routes for non-default locales.
    public static func loadLocalized(
        from relativeDirectory: String,
        in context: SiteBuildContext,
        locales: [LocaleIdentifier]? = nil,
        routePrefix: String = "/posts",
        includeDrafts: Bool? = nil
    ) throws -> LocalizedContentCollection {
        let targetLocales = locales ?? context.configuration.supportedLocales
        let defaultLocale = context.configuration.defaultLocale
        var map: [LocaleIdentifier: ContentCollection] = [:]
        for locale in targetLocales {
            let subDir = "\(relativeDirectory)/\(locale.languageCode)"
            let prefix =
                locale.languageCode == defaultLocale.languageCode
                ? routePrefix
                : "/\(locale.languageCode)\(routePrefix.hasPrefix("/") ? routePrefix : "/" + routePrefix)"
            let loaded = try load(from: subDir, in: context, routePrefix: prefix, includeDrafts: includeDrafts)
            let tagged = loaded.entries.map { entry in
                let header = ContentEntry.Header(
                    title: entry.title,
                    summary: entry.summary,
                    date: entry.date,
                    tags: entry.tags,
                    draft: entry.draft,
                    locale: entry.locale ?? locale,
                    fields: entry.header.fields
                )
                return ContentEntry(
                    slug: entry.slug,
                    path: entry.path,
                    header: header,
                    bodyMarkdown: entry.bodyMarkdown,
                    readingMinutes: entry.readingMinutes
                )
            }
            map[locale] = ContentCollection(entries: tagged)
        }
        return LocalizedContentCollection(collectionsByLocale: map)
    }

    static func parseFile(filename: String, raw: String, routePrefix: String) -> ContentEntry {
        let stem = filename.hasSuffix(".md") ? String(filename.dropLast(3)) : filename
        let (fileDate, fileSlug) = splitDatePrefix(stem)
        let (fields, tags, body) = splitFrontMatter(raw)

        let slug = fields["slug"] ?? fileSlug
        let date = fields["date"] ?? fileDate
        let title = fields["title"] ?? slug
        let summary = fields["summary"] ?? fields["description"] ?? ""
        let draft = fields["draft"]?.lowercased() == "true"
        let locale = fields["lang"].map { LocaleIdentifier($0) }
        let path = buildPath(prefix: routePrefix, slug: slug, date: date, permalink: fields["permalink"])
        let words = body.split { $0.isWhitespace || $0.isNewline }.count
        let readingMinutes = max(1, (words + 199) / 200)

        let header = ContentEntry.Header(
            title: title,
            summary: summary,
            date: date,
            tags: tags,
            draft: draft,
            locale: locale,
            fields: fields
        )
        return ContentEntry(
            slug: slug,
            path: path,
            header: header,
            bodyMarkdown: body,
            readingMinutes: readingMinutes
        )
    }

    static func splitDatePrefix(_ stem: String) -> (date: String?, slug: String) {
        let chars = Array(stem)
        guard chars.count > 11,
            chars[4] == "-", chars[7] == "-", chars[10] == "-",
            chars[0 ..< 4].allSatisfy(\.isNumber),
            chars[5 ..< 7].allSatisfy(\.isNumber),
            chars[8 ..< 10].allSatisfy(\.isNumber)
        else {
            return (nil, stem)
        }
        return (String(chars[0 ..< 10]), String(chars[11...]))
    }

    static func extractFrontMatterBlock(_ raw: String) -> (header: String, body: String)? {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else { return nil }
        let afterStart = normalized.dropFirst(4)
        guard let endRange = afterStart.range(of: "\n---\n") ?? afterStart.range(of: "\n---") else {
            return nil
        }
        return (
            String(afterStart[..<endRange.lowerBound]),
            String(afterStart[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func splitFrontMatter(_ raw: String) -> ([String: String], [String], String) {
        guard let (header, body) = extractFrontMatterBlock(raw) else {
            return ([:], [], raw.replacingOccurrences(of: "\r\n", with: "\n"))
        }
        var fields: [String: String] = [:]
        var tags: [String] = []
        var activeListKey: String?

        for rawLine in header.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            if let listKey = activeListKey, trimmed.hasPrefix("- ") {
                let item = unquote(String(trimmed.dropFirst(2)))
                if listKey == "tags", !item.isEmpty { tags.append(item) }
                continue
            }
            activeListKey = nil
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let val = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if val.isEmpty {
                activeListKey = key
            } else if key == "tags", val.hasPrefix("["), val.hasSuffix("]") {
                let inner = val.dropFirst().dropLast()
                tags.append(contentsOf: inner.split(separator: ",").map { unquote(String($0)) }.filter { !$0.isEmpty })
            } else {
                fields[key] = unquote(val)
            }
        }
        return (fields, tags, body)
    }

    private static func unquote(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.count >= 2,
            (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\""))
                || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'"))
        {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }

    private static func buildPath(prefix: String, slug: String, date: String?, permalink: String?) -> String {
        if let permalink, !permalink.isEmpty {
            return permalink.hasPrefix("/") ? permalink : "/\(permalink)"
        }
        let cleanPrefix = prefix == "/" ? "" : (prefix.hasSuffix("/") ? String(prefix.dropLast()) : prefix)
        return "\(cleanPrefix)/\(slug)"
    }
}

/// A single paginated slice returned by ``ContentCollection/paginated(perPage:firstPagePath:pagePathPrefix:)``.
public struct ContentPage: Sendable, Hashable {
    public let pageNumber: Int
    public let totalPages: Int
    public let entries: [ContentEntry]
    public let path: String
    public let previousPath: String?
    public let nextPath: String?

    public init(
        pageNumber: Int,
        totalPages: Int,
        entries: [ContentEntry],
        path: String,
        previousPath: String?,
        nextPath: String?
    ) {
        self.pageNumber = pageNumber
        self.totalPages = totalPages
        self.entries = entries
        self.path = path
        self.previousPath = previousPath
        self.nextPath = nextPath
    }
}

/// Paired multi-locale content collection loaded from `<dir>/<lang>/` subdirectories with
/// automatic `hreflang` alternate wiring across matching slugs.
public struct LocalizedContentCollection: Sendable, Hashable {
    public let collectionsByLocale: [LocaleIdentifier: ContentCollection]

    public init(collectionsByLocale: [LocaleIdentifier: ContentCollection]) {
        self.collectionsByLocale = collectionsByLocale
    }

    /// Returns the collection for a given locale, or an empty collection when none exist.
    public subscript(_ locale: LocaleIdentifier) -> ContentCollection {
        collectionsByLocale[locale] ?? ContentCollection(entries: [])
    }

    /// Generates ``SitePageEntry`` values across every loaded locale, pairing translated entries
    /// with identical slugs via `alternateLocales`.
    public func pages<P: Page>(
        in context: SiteBuildContext,
        section: PageSection = .posts,
        make: (ContentEntry, LocaleIdentifier) -> P
    ) -> [SitePageEntry] {
        var pathsBySlug: [String: [LocaleIdentifier: String]] = [:]
        for (locale, collection) in collectionsByLocale {
            for entry in collection.entries {
                pathsBySlug[entry.slug, default: [:]][locale] = entry.path
            }
        }
        var out: [SitePageEntry] = []
        for locale in context.configuration.supportedLocales {
            guard let collection = collectionsByLocale[locale] else { continue }
            for entry in collection.entries {
                let alternates = pathsBySlug[entry.slug] ?? [:]
                let route = context.route(entry.path, locale: locale, alternates: alternates)
                out.append(SitePageEntry(make(entry, locale), route: route, section: section, lastModified: entry.date))
            }
        }
        return out
    }
}
