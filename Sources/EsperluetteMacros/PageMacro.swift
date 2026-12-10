public import SwiftSyntax
internal import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

/// Implements `@Page("/about", localized: true, section: "pages")`: validates the route literal
/// at compile time, synthesizes `routePath` (plus `isLocalized` / `routeSection` when provided),
/// and adds `Page` conformance.
public struct PageMacro: MemberMacro, MemberAttributeMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        guard let varDecl = member.as(VariableDeclSyntax.self),
            varDecl.bindings.contains(where: {
                $0.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == "body"
            })
        else { return [] }
        let alreadyHasBuilder = varDecl.attributes.contains { attr in
            guard case .attribute(let syntax) = attr else { return false }
            let name = syntax.attributeName.trimmedDescription
            return name == "ViewBuilder" || name.hasSuffix(".ViewBuilder")
        }
        return alreadyHasBuilder ? [] : ["@EsperluetteCore.ViewBuilder"]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let parsed = parseArguments(from: node, in: context) else { return [] }
        let access = MacroHelpers.accessPrefix(of: declaration)
        var members: [DeclSyntax] = [
            "\(raw: access)static let routePath: String = \"\(raw: parsed.route)\""
        ]
        if let localized = parsed.localized {
            members.append("\(raw: access)static let isLocalized: Bool = \(raw: localized)")
        }
        if let section = parsed.section {
            members.append("\(raw: access)static let routeSection: String = \"\(raw: section)\"")
        }
        return members
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard parseArguments(from: node, in: context) != nil else { return [] }
        if explicitlyConformsToPage(declaration) { return [] }
        return MacroHelpers.conformanceExtension(of: type, to: "EsperluetteCore.Page")
    }

    private static func explicitlyConformsToPage(_ declaration: some DeclGroupSyntax) -> Bool {
        guard let inherited = declaration.inheritanceClause?.inheritedTypes else { return false }
        return inherited.contains { item in
            let name = item.type.trimmedDescription
            return name == "Page" || name.hasSuffix(".Page")
        }
    }

    private struct ParsedArgs {
        let route: String
        let localized: Bool?
        let section: String?
    }

    private static func parseArguments(
        from node: AttributeSyntax,
        in context: some MacroExpansionContext
    ) -> ParsedArgs? {
        guard case .argumentList(let args) = node.arguments,
            let first = args.first,
            let value = MacroHelpers.staticStringLiteral(from: first.expression)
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
        var localized: Bool?
        var section: String?
        for arg in args.dropFirst() {
            switch arg.label?.text {
                case "localized":
                    guard let boolLit = arg.expression.as(BooleanLiteralExprSyntax.self) else {
                        MacroHelpers.emitError(
                            id: "page.localizedLiteral",
                            message: "@Page `localized:` argument must be a boolean literal",
                            at: arg,
                            in: context
                        )
                        return nil
                    }
                    localized = boolLit.literal.tokenKind == .keyword(.true)
                case "section":
                    guard let sec = MacroHelpers.staticStringLiteral(from: arg.expression) else {
                        MacroHelpers.emitError(
                            id: "page.sectionLiteral",
                            message: "@Page `section:` argument must be a string literal",
                            at: arg,
                            in: context
                        )
                        return nil
                    }
                    section = sec
                default:
                    break
            }
        }
        return ParsedArgs(route: value, localized: localized, section: section)
    }
}
