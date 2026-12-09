/// Result builder for authoring typed ``StyleSheet`` blocks cleanly in Swift.
@resultBuilder
public enum StyleSheetBuilder {
    public static func buildBlock(_ parts: [CSSRule]...) -> [CSSRule] {
        parts.flatMap(\.self)
    }

    public static func buildExpression(_ rule: CSSRule) -> [CSSRule] {
        [rule]
    }

    public static func buildExpression(_ sheet: StyleSheet) -> [CSSRule] {
        sheet.rules
    }

    public static func buildOptional(_ rules: [CSSRule]?) -> [CSSRule] {
        rules ?? []
    }

    public static func buildEither(first rules: [CSSRule]) -> [CSSRule] {
        rules
    }

    public static func buildEither(second rules: [CSSRule]) -> [CSSRule] {
        rules
    }

    public static func buildArray(_ groups: [[CSSRule]]) -> [CSSRule] {
        groups.flatMap(\.self)
    }
}

/// A composable collection of typed ``CSSRule``s that can be co-located on any view or component.
public struct StyleSheet: Sendable, Hashable {
    public let rules: [CSSRule]

    public init(rules: [CSSRule] = []) {
        self.rules = rules
    }

    public init(@StyleSheetBuilder _ build: () -> [CSSRule]) {
        self.rules = build()
    }
}
