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
            MacroHelpers.emitError(
                id: "styleTokens.empty",
                message: "@StyleTokens requires at least one CSS class name literal",
                at: node,
                in: context
            )
            return []
        }

        let access = MacroHelpers.accessPrefix(of: declaration)
        var members: [DeclSyntax] = []
        var seen: Set<String> = []

        for arg in args {
            guard let rawName = MacroHelpers.staticStringLiteral(from: arg.expression) else {
                MacroHelpers.emitError(
                    id: "styleTokens.literal",
                    message: "@StyleTokens arguments must be plain string literals",
                    at: arg,
                    in: context
                )
                continue
            }
            guard isValidCSSClassName(rawName) else {
                MacroHelpers.emitError(
                    id: "styleTokens.invalidIdent",
                    message: "'\(rawName)' is not a valid CSS class identifier",
                    at: arg,
                    in: context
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
