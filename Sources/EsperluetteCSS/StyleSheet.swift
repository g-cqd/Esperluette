public import EsperluetteCore

public typealias StyleSheetBuilder = ArrayResultBuilder<CSSRule>

/// An ordered collection of ``CSSRule``s owned by a ``StyledComponent`` or site theme.
public struct StyleSheet: Sendable, Hashable {
    public let rules: [CSSRule]

    public init(rules: [CSSRule] = []) {
        self.rules = rules
    }

    public init(@StyleSheetBuilder _ content: () -> [CSSRule]) {
        self.rules = content()
    }
}
