/// Shared default implementations for flat-array `@resultBuilder` types across Esperluette.
public protocol ArrayCombiningResultBuilder {
    associatedtype ResultElement
}

extension ArrayCombiningResultBuilder {
    public static func buildBlock(_ parts: [ResultElement]...) -> [ResultElement] {
        parts.reduce(into: []) { $0.append(contentsOf: $1) }
    }

    public static func buildOptional(_ items: [ResultElement]?) -> [ResultElement] { items ?? [] }
    public static func buildEither(first items: [ResultElement]) -> [ResultElement] { items }
    public static func buildEither(second items: [ResultElement]) -> [ResultElement] { items }
    public static func buildArray(_ groups: [[ResultElement]]) -> [ResultElement] {
        groups.reduce(into: []) { $0 += $1 }
    }
    public static func buildLimitedAvailability(_ items: [ResultElement]) -> [ResultElement] { items }
}

/// Shared flat-array result builder reused across site routes, artifacts, and collections.
@resultBuilder
public enum ArrayResultBuilder<Element>: ArrayCombiningResultBuilder {
    public typealias ResultElement = Element

    public static func buildExpression(_ item: Element) -> [Element] { [item] }
    public static func buildExpression(_ items: [Element]) -> [Element] { items }
}
