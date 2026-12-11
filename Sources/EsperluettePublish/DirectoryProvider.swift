public import EsperluetteCore
public import Foundation

/// Filesystem-backed ``DataProvider`` scanning a predefined ``SiteDirectory`` and mapping each
/// matching file into a typed `Item`. Automatically registers the folder in `watchedPaths`.
public struct DirectoryProvider<Item: Sendable>: DataProvider {
    public typealias Value = [Item]

    public let directory: SiteDirectory
    public let fileExtension: String?
    public let recursive: Bool
    private let parse: @Sendable (String, String, Data) throws -> Item?

    public init(
        directory: SiteDirectory,
        fileExtension: String? = nil,
        recursive: Bool = false,
        parse: @escaping @Sendable (String, String, Data) throws -> Item?
    ) {
        self.directory = directory
        self.fileExtension = fileExtension
        self.recursive = recursive
        self.parse = parse
    }

    public var cacheKey: String {
        "dir:\(directory.relativePath):ext=\(fileExtension ?? "*"):rec=\(recursive)"
    }

    public var watchedPaths: [String] { [directory.relativePath] }

    public func load(in context: ProviderContext) async throws -> [Item] {
        let dirPath = context.resolvePath(directory)
        let fm = FileManager.default
        guard fm.fileExists(atPath: dirPath) else { return [] }

        let relativeFiles = try Self.enumerateFiles(in: dirPath, recursive: recursive, using: fm)
        var items: [Item] = []
        for rel in relativeFiles {
            if let ext = fileExtension, !rel.hasSuffix(".\(ext)") { continue }
            let fullPath = "\(dirPath)/\(rel)"
            let data = try Data(contentsOf: URL(fileURLWithPath: fullPath))
            let siteRel = directory.path(rel)
            if let parsed = try parse(rel, siteRel, data) {
                items.append(parsed)
            }
        }
        return items
    }

    static func enumerateFiles(in dirPath: String, recursive: Bool, using fm: FileManager) throws -> [String] {
        if !recursive {
            return try fm.contentsOfDirectory(atPath: dirPath).sorted()
        }
        guard let enumerator = fm.enumerator(atPath: dirPath) else { return [] }
        var files: [String] = []
        for case let rel as String in enumerator {
            let fileURL = URL(fileURLWithPath: "\(dirPath)/\(rel)")
            let isDir = (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if !isDir {
                files.append(rel)
            }
        }
        return files.sorted()
    }
}
