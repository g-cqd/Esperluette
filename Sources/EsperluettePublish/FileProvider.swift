public import EsperluetteCore
public import Foundation

/// Filesystem-backed ``DataProvider`` reading and decoding a single file relative to the site root
/// or a predefined ``SiteDirectory`` (e.g. `.data`, `.content`).
public struct FileProvider<Value: Sendable>: DataProvider {
    public let relativePath: String
    private let decode: @Sendable (Data, String) throws -> Value

    public init(
        _ relativePath: String,
        in directory: SiteDirectory? = nil,
        decode: @escaping @Sendable (Data, String) throws -> Value
    ) {
        self.relativePath = directory.map { $0.path(relativePath) } ?? relativePath
        self.decode = decode
    }

    public var cacheKey: String { "file:\(relativePath)" }
    public var watchedPaths: [String] { [relativePath] }

    public func load(in context: ProviderContext) async throws -> Value {
        let fullPath = context.resolvePath(relativePath)
        guard FileManager.default.fileExists(atPath: fullPath) else {
            throw ProviderError.fileNotFound(path: relativePath)
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: fullPath))
        return try decode(data, relativePath)
    }

    /// Reads and decodes a JSON file relative to the site root or `directory`.
    public static func json(
        _ relativePath: String,
        in directory: SiteDirectory? = nil
    ) -> Self where Value: Decodable {
        Self(relativePath, in: directory) { data, source in
            try ProviderDecoder.json(Value.self, from: data, source: source)
        }
    }

    /// Shorthand for decoding a JSON snapshot from the predefined `_data/` directory.
    public static func dataJSON(_ filename: String) -> Self where Value: Decodable {
        json(filename, in: .data)
    }

    /// Reads a UTF-8 text file relative to the site root or `directory`.
    public static func text(
        _ relativePath: String,
        in directory: SiteDirectory? = nil
    ) -> Self where Value == String {
        Self(relativePath, in: directory) { data, source in
            try ProviderDecoder.utf8(from: data, source: source)
        }
    }

    /// Reads raw bytes from a file relative to the site root or `directory`.
    public static func bytes(
        _ relativePath: String,
        in directory: SiteDirectory? = nil
    ) -> Self where Value == [UInt8] {
        Self(relativePath, in: directory) { data, _ in Array(data) }
    }
}
