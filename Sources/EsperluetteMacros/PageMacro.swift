public import SwiftSyntax
internal import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

/// Implements `@Page("/route")`: validates the route literal starts with `/`, synthesizes
/// `static let routePath`, and adds `Page` protocol conformance.
public struct PageMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let route = extractRoute(from: node, in: context) else { return [] }
        let access = MacroHelpers.accessPrefix(of: declaration)
        return ["\(raw: access)static let routePath: String = \"\(raw: route)\""]
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard extractRoute(from: node, in: context) != nil else { return [] }
        let ext: DeclSyntax = "extension \(type.trimmed): EsperluetteCore.Page {}"
        guard let extensionDecl = ext.as(ExtensionDeclSyntax.self) else { return [] }
        return [extensionDecl]
    }

    private static func extractRoute(
        from node: AttributeSyntax,
        in context: some MacroExpansionContext
    ) -> String? {
        guard
            case .argumentList(let args) = node.arguments,
            let first = args.first?.expression,
            let value = MacroHelpers.staticStringLiteral(from: first)
        else {
            MacroHelpers.emitError(
                id: "page.routeLiteral",
                message: "@Page requires a static string literal route path starting with '/'",
                at: node,
                in: context
            )
            return nil
        }
        guard value.hasPrefix("/") else {
            MacroHelpers.emitError(
                id: "page.leadingSlash",
                message: "@Page route path '\(value)' must start with '/'",
                at: first,
                in: context
            )
            return nil
        }
        return value
    }
}
