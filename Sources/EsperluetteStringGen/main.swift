internal import AemiIO
internal import EsperluetteLocalization
internal import Foundation

/// Build-tool executable invoked by `EsperluetteLocalizationPlugin` to turn `.xcstrings` files
/// into Xcode-26-style generated Swift symbols.
@main
struct EsperluetteStringGen {
    private struct UsageError: Error, CustomStringConvertible {
        var description: String {
            "usage: EsperluetteStringGen <input.xcstrings> <output.swift> [tableName]"
        }
    }

    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count >= 2 else {
            FileHandle.standardError.write(
                Data("usage: EsperluetteStringGen <input.xcstrings> <output.swift> [tableName]\n".utf8)
            )
            throw UsageError()
        }
        let inputURL = URL(fileURLWithPath: args[0])
        let outputPath = args[1]
        let table = args.count >= 3 ? args[2] : inputURL.deletingPathExtension().lastPathComponent
        let bytes = Array(try Data(contentsOf: inputURL))
        let catalog = try StringCatalog.decode(from: bytes)
        let swiftSource = StringSymbolGenerator.generate(
            catalog: catalog,
            table: table,
            emitHelper: table == "Localizable"
        )
        try AtomicFile.replace(at: outputPath, with: Array(swiftSource.utf8))
    }
}
