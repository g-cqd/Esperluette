public import SwiftSyntax
internal import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

/// Implements `@Component`: synthesizes a deterministic `scopedClass` and `part(_:)` CSS class
/// generator and adds `AemiStyledComponent` conformance so co-located styles are auto-collected
/// by `RenderSession` and compacted/pruned by `AemiCSSOptimizer`.
public struct ComponentMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let name = typeName(of: declaration) else {
            MacroHelpers.emitError(
                id: "component.nominalType",
                message: "@Component may only be applied to a struct, enum, or class declaration",
                at: node,
                in: context
            )
            return []
        }
        let access = MacroHelpers.accessPrefix(of: declaration)
        let slug = kebabCase(name)
        return [
            "\(raw: access)static let scopedClass = AemiCSS.CSSClass(\"es-cmp-\(raw: slug)\")",
            "\(raw: access)static let parts = EsperluetteHTML.ComponentParts(prefix: \"es-cmp-\(raw: slug)\")",
            "\(raw: access)var parts: EsperluetteHTML.ComponentParts { Self.parts }",
            """
            \(raw: access)static func part(_ name: String) -> AemiCSS.CSSClass {
                AemiCSS.CSSClass("es-cmp-\(raw: slug)-\\(name)")
            }
            """
        ]
    }

    private static func typeName(of decl: some DeclGroupSyntax) -> String? {
        if let s = decl.as(StructDeclSyntax.self) { return s.name.text }
        if let c = decl.as(ClassDeclSyntax.self) { return c.name.text }
        if let e = decl.as(EnumDeclSyntax.self) { return e.name.text }
        return nil
    }

    private static func kebabCase(_ name: String) -> String {
        var out = ""
        for (idx, ch) in name.enumerated() {
            if ch.isUppercase {
                if idx > 0 { out.append("-") }
                out.append(ch.lowercased())
            } else {
                out.append(ch)
            }
        }
        return out
    }
}

extension ComponentMacro: ExtensionMacro {
    public static func expansion(
        of _: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo _: [TypeSyntax],
        in _: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        typeName(of: declaration) != nil
            ? MacroHelpers.conformanceExtension(of: type, to: "EsperluetteHTML.AemiStyledComponent")
            : []
    }
}

/// Implements `@Style`: marks a co-located `static var style: AemiCSS.StyleSheet` inside a
/// `@Component` and bridges it to `AemiStyledComponent.styleSheet`.
public struct StyleMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard
            let varDecl = declaration.as(VariableDeclSyntax.self),
            let binding = varDecl.bindings.first,
            let ident = binding.pattern.as(IdentifierPatternSyntax.self)
        else {
            MacroHelpers.emitError(
                id: "style.variable",
                message:
                    "@Style must be attached to a static StyleSheet property (e.g. `static var style: StyleSheet`)",
                at: node,
                in: context
            )
            return []
        }
        let propName = ident.identifier.text
        guard propName != "styleSheet" else { return [] }
        let isPublic = varDecl.modifiers.contains { $0.name.text == "public" }
        let access = isPublic ? "public " : ""
        return ["\(raw: access)static var styleSheet: AemiCSS.StyleSheet { \(raw: propName) }"]
    }
}
