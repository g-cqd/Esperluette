internal import AemiMacroSupport
internal import SwiftDiagnostics
public import SwiftSyntax
internal import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

/// Implements `@StyleTokens("card", "card-head")`: validates CSS class identifiers at compile time
/// and synthesizes typed `StyleToken` static properties to eliminate stringly-typed class drift.
public struct StyleTokensMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard case .argumentList(let args) = node.arguments, !args.isEmpty else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(node),
                    message: SimpleDiagnostic(
                        message: "@StyleTokens requires at least one CSS class name literal",
                        diagnosticID: MessageID(domain: "EsperluetteMacros", id: "styleTokens.empty"),
                        severity: .error
                    )
                )
            )
            return []
        }

        let isPublic = declaration.modifiers.contains { $0.name.tokenKind == .keyword(.public) }
        let access = isPublic ? "public " : ""
        var members: [DeclSyntax] = []
        var seen: Set<String> = []

        for arg in args {
            guard
                let literal = arg.expression.as(StringLiteralExprSyntax.self),
                literal.segments.count == 1,
                case .stringSegment(let segment)? = literal.segments.first
            else {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(arg),
                        message: SimpleDiagnostic(
                            message: "@StyleTokens arguments must be plain string literals",
                            diagnosticID: MessageID(domain: "EsperluetteMacros", id: "styleTokens.literal"),
                            severity: .error
                        )
                    )
                )
                continue
            }
            let rawName = segment.content.text
            guard isValidCSSClassName(rawName) else {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(literal),
                        message: SimpleDiagnostic(
                            message: "'\(rawName)' is not a valid CSS class identifier",
                            diagnosticID: MessageID(domain: "EsperluetteMacros", id: "styleTokens.invalidIdent"),
                            severity: .error
                        )
                    )
                )
                continue
            }
            let propName = camelCase(rawName)
            guard seen.insert(propName).inserted else { continue }
            members.append(
                "\(raw: access)static let \(raw: propName) = EsperluetteCSS.StyleToken(\"\(raw: rawName)\")"
            )
        }
        return members
    }

    private static func isValidCSSClassName(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first else { return false }
        let validLead =
            (first.value >= 65 && first.value <= 90)
            || (first.value >= 97 && first.value <= 122)
            || first == "_" || first == "-"
        guard validLead else { return false }
        return name.unicodeScalars.allSatisfy { s in
            (s.value >= 65 && s.value <= 90)
                || (s.value >= 97 && s.value <= 122)
                || (s.value >= 48 && s.value <= 57)
                || s == "_" || s == "-"
        }
    }

    private static func camelCase(_ raw: String) -> String {
        let parts = raw.split { $0 == "-" || $0 == "_" }
        guard let first = parts.first else { return raw }
        let rest = parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }
        return ([first.lowercased()] + rest).joined()
    }
}
