internal import SwiftCompilerPlugin
internal import SwiftSyntaxMacros

@main
struct EsperluetteMacrosPlugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [
        PageMacro.self,
        StyleTokensMacro.self,
        ComponentMacro.self,
        StyleMacro.self,
        EntryMacro.self
    ]
}
