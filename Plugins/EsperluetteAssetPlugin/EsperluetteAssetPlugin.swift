import Foundation
import PackagePlugin

/// SwiftPM BuildToolPlugin scanning a target's `assets/` directory (if present) and generating
/// compile-time type-safe `SiteAssets` (`EsperluetteCore.AssetResource`) constants with SHA-256 digests.
@main
struct EsperluetteAssetPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        guard let sourceModule = target.sourceModule else { return [] }
        let assetsDir = sourceModule.directoryURL.appending(path: "assets")
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: assetsDir.path, isDirectory: &isDir), isDir.boolValue else {
            return []
        }

        let tool = try context.tool(named: "EsperluetteAssetGen")
        let outURL = context.pluginWorkDirectoryURL.appending(path: "GeneratedSiteAssets.swift")
        let inputs = Self.collectFiles(in: assetsDir)
        return [
            .buildCommand(
                displayName: "Generate typed SiteAssets manifest",
                executable: tool.url,
                arguments: [assetsDir.path, outURL.path, "assets"],
                inputFiles: inputs,
                outputFiles: [outURL]
            )
        ]
    }

    private static func collectFiles(in directory: URL) -> [URL] {
        var inputs: [URL] = []
        if let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator
            where (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                inputs.append(fileURL)
            }
        }
        return inputs.sorted { $0.path < $1.path }
    }
}
