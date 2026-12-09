public import EsperluetteCore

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

/// Extension paradigm for co-locating styles with any built-in, theme, or site-specific ``View``.
///
/// Whenever the renderer visits a `StyledComponent`, it registers ``styles`` once into the page's
/// ``StyleSheetPreferenceKey``. The two-pass ``CSSLinker`` then tree-shakes unused rules, merges
/// identical declaration blocks, minifies, and compacts class names in release builds.
public protocol StyledComponent: View {
    static var styles: StyleSheet { get }
}

/// Upward preference key collecting ``StyleSheet`` fragments from every ``StyledComponent``
/// rendered on a page.
public enum StyleSheetPreferenceKey: ArrayPreferenceKey {
    public typealias Element = CSSRule
}

/// Upward preference key recording every ``StyleToken`` actually emitted in rendered HTML.
public enum UsedTokensPreferenceKey: PreferenceKey {
    public static var defaultValue: Set<StyleToken> { [] }

    public static func reduce(value: inout Set<StyleToken>, nextValue: () -> Set<StyleToken>) {
        value.formUnion(nextValue())
    }
}
