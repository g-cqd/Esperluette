internal import AemiMacroSupport
internal import SwiftDiagnostics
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
        let isPublic = declaration.modifiers.contains { $0.name.tokenKind == .keyword(.public) }
        let access = isPublic ? "public " : ""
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
            let first = args.first?.expression.as(StringLiteralExprSyntax.self),
            first.segments.count == 1,
            case .stringSegment(let segment)? = first.segments.first
        else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(node),
                    message: SimpleDiagnostic(
                        message: "@Page requires a static string literal route path starting with '/'",
                        diagnosticID: MessageID(domain: "EsperluetteMacros", id: "page.routeLiteral"),
                        severity: .error
                    )
                )
            )
            return nil
        }
        let value = segment.content.text
        guard value.hasPrefix("/") else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(first),
                    message: SimpleDiagnostic(
                        message: "@Page route path '\(value)' must start with '/'",
                        diagnosticID: MessageID(domain: "EsperluetteMacros", id: "page.leadingSlash"),
                        severity: .error
                    )
                )
            )
            return nil
        }
        return value
    }
}
