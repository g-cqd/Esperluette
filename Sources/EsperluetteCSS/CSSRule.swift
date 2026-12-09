/// A single CSS `property: value` declaration.
public struct CSSDeclaration: Sendable, Hashable {
    public let property: String
    public let value: String

    public init(_ property: String, _ value: String) {
        self.property = property
        self.value = value
    }

    /// Minified CSS representation (`property:value`).
    public var minified: String {
        "\(property):\(CSSMinifier.minifyValue(value))"
    }
}

/// Optional at-rule wrapper around a ``CSSRule`` (e.g. `@media`, `@supports`, `@container`).
public enum CSSCondition: Sendable, Hashable {
    case media(String)
    case supports(String)
    case container(String)

    public var preamble: String {
        switch self {
            case .media(let query): "@media \(CSSMinifier.minifyValue(query))"
            case .supports(let query): "@supports \(CSSMinifier.minifyValue(query))"
            case .container(let query): "@container \(CSSMinifier.minifyValue(query))"
        }
    }
}

/// A CSS rule registered by a component, theme, or site extension.
public enum CSSRule: Sendable, Hashable {
    /// A rule targeting one or more ``StyleToken``s (eligible for dead-rule tree-shaking and
    /// release class compaction). `suffix` supports pseudo-classes/descendants (e.g. `":hover"`).
    case styled(
        layer: CSSLayer,
        token: StyleToken,
        suffix: String = "",
        condition: CSSCondition? = nil,
        declarations: [CSSDeclaration]
    )

    /// A structural or element rule (e.g. `:root`, `body`, `h1, h2`). Always retained in output
    /// unless `requiredTokens` is non-empty and none of them appear in the rendered HTML.
    case selector(
        layer: CSSLayer,
        selector: String,
        requiredTokens: [StyleToken] = [],
        condition: CSSCondition? = nil,
        declarations: [CSSDeclaration]
    )

    /// Unlayered top-level at-rule such as `@font-face` or `@keyframes`.
    case atRule(header: String, body: String, requiredTokens: [StyleToken] = [])
}
