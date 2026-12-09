import Foundation
import PackagePlugin

/// SwiftPM BuildToolPlugin mirroring Xcode 26's `STRING_CATALOG_GENERATE_SYMBOLS`: scans every
/// `.xcstrings` file in a target and generates type-safe `LocalizedResource` symbols at build time.
@main
struct EsperluetteLocalizationPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        guard let sourceModule = target.sourceModule else { return [] }
        let catalogs = sourceModule.sourceFiles(withSuffix: "xcstrings")
        guard !catalogs.isEmpty else { return [] }

        let tool = try context.tool(named: "EsperluetteStringGen")
        return catalogs.map { file in
            let table = file.url.deletingPathExtension().lastPathComponent
            let outURL = context.pluginWorkDirectoryURL.appending(path: "GeneratedStrings+\(table).swift")
            return .buildCommand(
                displayName: "Generate String Catalog symbols (\(table).xcstrings)",
                executable: tool.url,
                arguments: [file.url.path, outURL.path, table],
                inputFiles: [file.url],
                outputFiles: [outURL]
            )
        }
    }
}
