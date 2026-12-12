public import SwiftSyntax
internal import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

/// Implements the unified `@Page` macro across static pages, nested child pages, error pages,
/// and dynamic child pages with compile-time route validation.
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
        var members: [DeclSyntax] = []

        if let errorExpr = parsed.errorExpr {
            let localized = parsed.localized ?? false
            members.append("\(raw: access)static let pageKind: EsperluetteCore.PageKind = .error(\(raw: errorExpr))")
            members.append(
                "\(raw: access)static var routePath: String { EsperluetteCore.PageKind.error(\(raw: errorExpr)).errorRoutePath }"
            )
            members.append("\(raw: access)static let isLocalized: Bool = \(raw: localized)")
            members.append("\(raw: access)static let routeSection: EsperluetteCore.PageSection = .error")
            return members
        }

        if let parentType = parsed.parentType {
            let declaredName = declaredTypeName(of: declaration)
            let strippedParent = parentType.split(separator: ".").last.map(String.init) ?? parentType
            if parentType == "Self" || (declaredName != nil && strippedParent == declaredName) {
                MacroHelpers.emitError(
                    id: "page.selfParent",
                    message: "@Page cannot declare itself as its own parent (route cycle)",
                    at: node,
                    in: context
                )
                return []
            }
            members.append("\(raw: access)typealias Parent = \(raw: parentType)")
        }

        if let route = parsed.route {
            if let parentType = parsed.parentType, !route.hasPrefix("/") {
                members.append(
                    "\(raw: access)static var routePath: String { EsperluetteCore.RoutePath.join(\(raw: parentType).routePath, \"\(raw: route)\") }"
                )
                members.append("\(raw: access)static let relativeRouteSegment: String? = \"\(raw: route)\"")
            } else {
                members.append("\(raw: access)static let routePath: String = \"\(raw: route)\"")
            }
        } else if parsed.parentType != nil {
            members.append("\(raw: access)static let routePath: String = \"/\"")
        }

        if let localized = parsed.localized {
            members.append("\(raw: access)static let isLocalized: Bool = \(raw: localized)")
        }
        if let sectionExpr = parsed.sectionExpr {
            members.append("\(raw: access)static let routeSection: EsperluetteCore.PageSection = \(raw: sectionExpr)")
        }
        if let aliasesExpr = parsed.aliasesExpr {
            members.append("\(raw: access)static let routeAliases: [EsperluetteCore.RouteAlias] = \(raw: aliasesExpr)")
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

    private static func declaredTypeName(of declaration: some DeclGroupSyntax) -> String? {
        declaration.asProtocol((any NamedDeclSyntax).self)?.name.text
    }

    private static func explicitlyConformsToPage(_ declaration: some DeclGroupSyntax) -> Bool {
        guard let inherited = declaration.inheritanceClause?.inheritedTypes else { return false }
        return inherited.contains { item in
            let name = item.type.trimmedDescription
            return name == "Page" || name.hasSuffix(".Page")
                || name == "DynamicPage" || name.hasSuffix(".DynamicPage")
        }
    }

    private struct ParsedArgs {
        var route: String?
        var parentType: String?
        var errorExpr: String?
        var localized: Bool?
        var sectionExpr: String?
        var aliasesExpr: String?
    }

    private static func parseArguments(
        from node: AttributeSyntax,
        in context: some MacroExpansionContext
    ) -> ParsedArgs? {
        guard case .argumentList(let args) = node.arguments, !args.isEmpty else {
            MacroHelpers.emitError(
                id: "page.missingArgs",
                message: "@Page requires a route path literal, `parent:`, or `error:` argument",
                at: node,
                in: context
            )
            return nil
        }

        var parsed = ParsedArgs()
        var routeNode: LabeledExprSyntax?

        for arg in args {
            switch arg.label?.text {
                case nil:
                    guard let value = MacroHelpers.staticStringLiteral(from: arg.expression) else {
                        MacroHelpers.emitError(
                            id: "page.routeLiteral",
                            message: "@Page route path must be a static string literal",
                            at: arg,
                            in: context
                        )
                        return nil
                    }
                    parsed.route = value
                    routeNode = arg
                case "error":
                    parsed.errorExpr = arg.expression.trimmedDescription
                case "parent":
                    guard let typeName = parentTypeName(from: arg.expression) else {
                        MacroHelpers.emitError(
                            id: "page.parentType",
                            message: "@Page `parent:` must be a Page type expression such as `CVPage.self`",
                            at: arg,
                            in: context
                        )
                        return nil
                    }
                    parsed.parentType = typeName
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
                    parsed.localized = boolLit.literal.tokenKind == .keyword(.true)
                case "section":
                    parsed.sectionExpr = arg.expression.trimmedDescription
                case "aliases":
                    parsed.aliasesExpr = arg.expression.trimmedDescription
                default:
                    break
            }
        }

        if let route = parsed.route, let routeNode {
            guard validateRoute(route, hasParent: parsed.parentType != nil, at: routeNode, in: context) else {
                return nil
            }
        } else if parsed.errorExpr == nil && parsed.parentType == nil {
            MacroHelpers.emitError(
                id: "page.routeLiteral",
                message: "@Page requires a static string literal route path, `parent:`, or `error:`",
                at: node,
                in: context
            )
            return nil
        }

        return parsed
    }

    private static func validateRoute(
        _ value: String,
        hasParent: Bool,
        at node: some SyntaxProtocol,
        in context: some MacroExpansionContext
    ) -> Bool {
        if value.isEmpty {
            MacroHelpers.emitError(
                id: "page.emptyRoute",
                message: "@Page route path cannot be empty (use \"/\" for the site root)",
                at: node,
                in: context
            )
            return false
        }
        if !hasParent && !value.hasPrefix("/") {
            MacroHelpers.emitError(
                id: "page.leadingSlash",
                message: "@Page route path '\(value)' must start with '/' unless a `parent:` Page type is specified",
                at: node,
                in: context
            )
            return false
        }
        let lower = value.lowercased()
        if lower.hasSuffix(".html") || lower.hasSuffix(".htm") {
            MacroHelpers.emitError(
                id: "page.noHTMLExtension",
                message:
                    "@Page route '\(value)' must be extensionless; remove '.html' (for HTTP error pages, use `@Page(error: .notFound)`)",
                at: node,
                in: context
            )
            return false
        }
        if value.contains("//") || value.contains("?") || value.contains("#")
            || value.contains(where: \.isWhitespace)
        {
            MacroHelpers.emitError(
                id: "page.invalidRouteCharacters",
                message: "@Page route '\(value)' cannot contain '//', whitespace, '?', or '#'",
                at: node,
                in: context
            )
            return false
        }
        if value.count > 1 && value.hasSuffix("/") {
            MacroHelpers.emitError(
                id: "page.trailingSlash",
                message: "@Page route '\(value)' must not have a trailing '/'",
                at: node,
                in: context
            )
            return false
        }
        return true
    }

    private static func parentTypeName(from expr: ExprSyntax) -> String? {
        guard let member = expr.as(MemberAccessExprSyntax.self),
            member.declName.baseName.text == "self",
            let base = member.base
        else { return nil }
        return base.trimmedDescription
    }
}
