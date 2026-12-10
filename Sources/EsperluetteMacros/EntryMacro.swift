internal import SwiftSyntax
internal import SwiftSyntaxBuilder
internal import SwiftSyntaxMacros

/// Implements SwiftUI-style `@Entry` on `extension EnvironmentValues` stored properties,
/// synthesizing a private `EnvironmentKey` peer type and `get`/`set` accessors.
struct EntryMacro: AccessorMacro, PeerMacro {
    static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let info = parseBinding(from: declaration, at: node, in: context, emitDiagnostics: true) else {
            return []
        }
        let typeClause = info.typeAnnotation.map { ": \($0)" } ?? ""
        return [
            """
            private struct __Key_\(raw: info.name): EnvironmentKey {
                static let defaultValue\(raw: typeClause) = \(raw: info.initializer)
            }
            """
        ]
    }

    static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        guard let info = parseBinding(from: declaration, at: node, in: context, emitDiagnostics: false) else {
            return []
        }
        return [
            "get { self[__Key_\(raw: info.name).self] }",
            "set { self[__Key_\(raw: info.name).self] = newValue }"
        ]
    }

    private struct BindingInfo {
        let name: String
        let typeAnnotation: String?
        let initializer: String
    }

    private static func parseBinding(
        from declaration: some DeclSyntaxProtocol,
        at node: AttributeSyntax,
        in context: some MacroExpansionContext,
        emitDiagnostics: Bool
    ) -> BindingInfo? {
        guard let varDecl = declaration.as(VariableDeclSyntax.self),
            varDecl.bindingSpecifier.tokenKind == .keyword(.var),
            varDecl.bindings.count == 1,
            let binding = varDecl.bindings.first,
            let pattern = binding.pattern.as(IdentifierPatternSyntax.self)
        else {
            if emitDiagnostics {
                MacroHelpers.emitError(
                    id: "entry.singleVar",
                    message: "@Entry must be applied to a single `var` property declaration",
                    at: node,
                    in: context
                )
            }
            return nil
        }
        guard let initializer = binding.initializer else {
            if emitDiagnostics {
                MacroHelpers.emitError(
                    id: "entry.defaultValue",
                    message: "@Entry property '\(pattern.identifier.text)' must provide a default value",
                    at: node,
                    in: context
                )
            }
            return nil
        }
        let typeText = binding.typeAnnotation?.type.trimmedDescription
        return BindingInfo(
            name: pattern.identifier.text,
            typeAnnotation: typeText,
            initializer: initializer.value.trimmedDescription
        )
    }
}
