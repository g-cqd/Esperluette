internal import AemiJSON
internal import AemiSearch
internal import EsperluetteCore
internal import Foundation

/// Lightweight static search record emitted by ``SearchIndexGenerator`` for client-side or
/// agentic search without any server runtime.
public struct SearchIndexEntry: Codable, Sendable, Hashable {
    public let title: String
    public let path: String
    public let summary: String
    public let tags: [String]
    public let date: String?
    public let locale: String?
    public let readingMinutes: Int
    public let excerpt: String

    public init(
        title: String,
        path: String,
        summary: String,
        tags: [String],
        date: String? = nil,
        locale: String? = nil,
        readingMinutes: Int = 1,
        excerpt: String = ""
    ) {
        self.title = title
        self.path = path
        self.summary = summary
        self.tags = tags
        self.date = date
        self.locale = locale
        self.readingMinutes = readingMinutes
        self.excerpt = excerpt
    }
}

/// Encodes ``ContentEntry`` collections into a compact JSON search index (`search-index.json`).
public enum SearchIndexGenerator {
    /// Builds search records from ``ContentEntry`` items, trimming Markdown syntax into clean excerpts.
    public static func entries(from items: [ContentEntry], maxExcerptLength: Int = 240) -> [SearchIndexEntry] {
        items.map { item in
            SearchIndexEntry(
                title: item.title,
                path: item.path,
                summary: item.summary,
                tags: item.tags,
                date: item.date,
                locale: item.locale?.code,
                readingMinutes: item.readingMinutes,
                excerpt: plainExcerpt(from: item.bodyMarkdown, limit: maxExcerptLength)
            )
        }
    }

    /// Encodes `items` into deterministic UTF-8 JSON bytes via `AemiJSON`.
    public static func encode(entries items: [ContentEntry], maxExcerptLength: Int = 240) throws -> [UInt8] {
        let records = entries(from: items, maxExcerptLength: maxExcerptLength)
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        return try encoder.encodeToBytes(records)
    }

    /// Builds a prefix-sharded Robertson & Zaragoza (2009) **BM25F** static search index via
    /// `AemiSearch.BM25FIndex`, returning a map of relative file paths (`manifest.json`, `shards/<prefix>.json`)
    /// to deterministic UTF-8 JSON bytes.
    public static func encodeBM25FShards(
        entries items: [ContentEntry],
        prefixLength: Int = 2,
        maxExcerptLength: Int = 240
    ) throws -> [String: [UInt8]] {
        let records = entries(from: items, maxExcerptLength: maxExcerptLength)
        var bm25f = BM25FIndex()
        for (idx, item) in items.enumerated() {
            let rec = records[idx]
            bm25f.add(
                BM25FIndex.Document(
                    id: rec.path,
                    fields: [
                        "title": rec.title,
                        "tags": rec.tags.joined(separator: " "),
                        "body": "\(rec.summary) \(item.bodyMarkdown)"
                    ],
                    metadata: ["path": rec.path, "title": rec.title]
                )
            )
        }
        let snapshot = bm25f.buildStaticSnapshot(prefixLength: prefixLength)
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted

        var files: [String: [UInt8]] = [:]
        let manifest = ShardedSearchManifest(
            algorithm: "bm25f",
            prefixLength: max(1, prefixLength),
            maxScore: snapshot.maxScore,
            prefixes: snapshot.shards.map(\.prefix),
            documents: records
        )
        files["manifest.json"] = try encoder.encodeToBytes(manifest)

        for shard in snapshot.shards {
            var encodedTerms: [String: [[Int]]] = [:]
            for (term, list) in shard.postingsByTerm {
                encodedTerms[term] = list.map { [$0.documentIndex, Int($0.scoreQ16)] }
            }
            files["shards/\(shard.prefix).json"] = try encoder.encodeToBytes(encodedTerms)
        }
        return files
    }

    static func plainExcerpt(from markdown: String, limit: Int) -> String {
        guard limit > 0 else { return "" }
        var cleaned = markdown
        for marker in ["```", "`", "**", "##", "#"] {
            cleaned = cleaned.replacingOccurrences(of: marker, with: marker == "```" ? " " : "")
        }
        let collapsed = cleaned.split { $0.isWhitespace || $0.isNewline }.joined(separator: " ")
        guard collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

extension SiteArtifact {
    /// Emits a static JSON search index (e.g. `search-index.json`) built from ``ContentEntry`` items.
    public static func searchIndex(
        path: String = "search-index.json",
        entries: [ContentEntry],
        maxExcerptLength: Int = 240
    ) -> SiteArtifact {
        .custom { context in
            let bytes = try SearchIndexGenerator.encode(entries: entries, maxExcerptLength: maxExcerptLength)
            try SiteArtifact.writeArtifactFile(bytes: bytes, relativePath: path, in: context)
        }
    }

    /// Emits a prefix-sharded BM25F static search index (`<directory>/manifest.json` +
    /// `<directory>/shards/<prefix>.json`) powered by `AemiSearch.BM25FIndex`.
    public static func shardedSearchIndex(
        directory: String = "search",
        entries: [ContentEntry],
        prefixLength: Int = 2,
        maxExcerptLength: Int = 240
    ) -> SiteArtifact {
        .custom { context in
            let files = try SearchIndexGenerator.encodeBM25FShards(
                entries: entries,
                prefixLength: prefixLength,
                maxExcerptLength: maxExcerptLength
            )
            let baseDir = directory.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            for (rel, bytes) in files.sorted(by: { $0.key < $1.key }) {
                let target = baseDir.isEmpty ? rel : "\(baseDir)/\(rel)"
                try SiteArtifact.writeArtifactFile(bytes: bytes, relativePath: target, in: context)
            }
        }
    }

    static func writeArtifactFile(bytes: [UInt8], relativePath: String, in context: SiteBuildContext) throws {
        let dest = URL(fileURLWithPath: context.outputDirectory).appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(bytes).write(to: dest, options: .atomic)
    }
}

private struct ShardedSearchManifest: Encodable {
    let algorithm: String
    let prefixLength: Int
    let maxScore: Double
    let prefixes: [String]
    let documents: [SearchIndexEntry]
}
