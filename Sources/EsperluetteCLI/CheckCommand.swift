internal import ArgumentParser

/// Audits every emitted `.html` file in a directory against Esperluette's a11y, MWG, and security rules.
struct CheckCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "check",
        abstract: "Validate HTML5, accessibility, external link hygiene, and byte budgets."
    )

    @OptionGroup var output: OutputDirectoryOptions
    @OptionGroup var audit: AuditOptions

    func run() throws {
        try audit.execute(directory: output.directory, label: "check")
    }
}
