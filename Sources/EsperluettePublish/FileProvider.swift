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
}

extension FileProvider where Value: Decodable {
    /// Reads and decodes a JSON file relative to the site root or `directory` via `AemiJSON`.
    public static func json(_ relativePath: String, in directory: SiteDirectory? = nil) -> Self {
        Self(relativePath, in: directory) { try ProviderDecoder.json(Value.self, from: $0, source: $1) }
    }

    /// Shorthand for decoding a JSON snapshot from the predefined `_data/` directory.
    public static func dataJSON(_ filename: String) -> Self {
        json(filename, in: .data)
    }

    /// Reads and decodes a YAML file relative to the site root or `directory` via `AemiYAML`.
    public static func yaml(_ relativePath: String, in directory: SiteDirectory? = nil) -> Self {
        Self(relativePath, in: directory) { try ProviderDecoder.yaml(Value.self, from: Array($0), source: $1) }
    }

    /// Reads and decodes a TOML file relative to the site root or `directory` via `AemiTOML`.
    public static func toml(_ relativePath: String, in directory: SiteDirectory? = nil) -> Self {
        Self(relativePath, in: directory) { try ProviderDecoder.toml(Value.self, from: Array($0), source: $1) }
    }
}

extension FileProvider where Value == String {
    /// Reads a UTF-8 text file relative to the site root or `directory`.
    public static func text(_ relativePath: String, in directory: SiteDirectory? = nil) -> Self {
        Self(relativePath, in: directory) { try ProviderDecoder.utf8(from: $0, source: $1) }
    }
}

extension FileProvider where Value == [UInt8] {
    /// Reads raw bytes from a file relative to the site root or `directory`.
    public static func bytes(_ relativePath: String, in directory: SiteDirectory? = nil) -> Self {
        Self(relativePath, in: directory) { data, _ in Array(data) }
    }
}
