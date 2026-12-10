internal import AemiMacroSupport
internal import SwiftDiagnostics
internal import SwiftSyntax
internal import SwiftSyntaxBuilder
internal import SwiftSyntaxMacros

enum MacroHelpers {
    static func staticStringLiteral(from expr: ExprSyntax) -> String? {
        guard
            let literal = expr.as(StringLiteralExprSyntax.self),
            literal.segments.count == 1,
            case .stringSegment(let segment)? = literal.segments.first
        else {
            return nil
        }
        return segment.content.text
    }

    static func accessPrefix(of declaration: some DeclGroupSyntax) -> String {
        declaration.modifiers.contains { $0.name.tokenKind == .keyword(.public) } ? "public " : ""
    }

    static func conformanceExtension(
        of type: some TypeSyntaxProtocol,
        to protocolName: String
    ) -> [ExtensionDeclSyntax] {
        let decl: DeclSyntax = "extension \(type.trimmed): \(raw: protocolName) {}"
        return decl.as(ExtensionDeclSyntax.self).map { [$0] } ?? []
    }

    static func emitError(
        id: String,
        message: String,
        at node: some SyntaxProtocol,
        in context: some MacroExpansionContext
    ) {
        context.diagnose(
            Diagnostic(
                node: Syntax(node),
                message: SimpleDiagnostic(
                    message: message,
                    diagnosticID: MessageID(domain: "EsperluetteMacros", id: id),
                    severity: .error
                )
            )
        )
    }
}
