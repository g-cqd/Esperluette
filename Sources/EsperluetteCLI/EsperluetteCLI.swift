internal import ArgumentParser

/// Root CLI entry point for `esperluette` (`check`, `serve`).
@main
struct EsperluetteCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "esperluette",
        abstract: "Audit and serve static sites built with Esperluette.",
        version: "0.1.0",
        subcommands: [CheckCommand.self, ServeCommand.self, OptimizeSVGCommand.self]
    )
}
