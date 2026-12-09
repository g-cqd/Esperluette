/// Deterministic CSS `@layer` cascade order emitted at the top of every linked stylesheet.
///
/// Consuming sites can supersede theme rules cleanly by registering styles in ``overrides`` without
/// fighting selector specificity.
public enum CSSLayer: Int, CaseIterable, Sendable, Hashable, Comparable {
    case reset = 0
    case tokens = 1
    case base = 2
    case components = 3
    case layout = 4
    case overrides = 5
    case touch = 6
    case print = 7

    public var name: String {
        switch self {
            case .reset: "reset"
            case .tokens: "tokens"
            case .base: "base"
            case .components: "components"
            case .layout: "layout"
            case .overrides: "overrides"
            case .touch: "touch"
            case .print: "print"
        }
    }

    public static func < (lhs: CSSLayer, rhs: CSSLayer) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Canonical `@layer reset,tokens,...;` declaration emitted before any layer block.
    public static var orderDeclaration: String {
        "@layer " + allCases.map(\.name).joined(separator: ",") + ";"
    }
}
