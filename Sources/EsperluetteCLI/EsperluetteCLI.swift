internal import ArgumentParser

/// Root CLI entry point for `esperluette` (`init`, `dev`, `check`, `serve`, `optimize-svg`).
@main
struct EsperluetteCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "esperluette",
        abstract: "Scaffold, develop, audit, optimize, and serve static sites built with Esperluette.",
        version: "0.14.2",
        subcommands: [
            InitCommand.self,
            DevCommand.self,
            AuditCommand.self,
            CheckCommand.self,
            ServeCommand.self,
            OptimizeSVGCommand.self
        ]
    )
}
