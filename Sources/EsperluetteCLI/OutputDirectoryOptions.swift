internal import ArgumentParser

/// Shared positional output directory argument used by CLI subcommands.
struct OutputDirectoryOptions: ParsableArguments {
    @Argument(help: "Built site output directory.")
    var directory: String
}
