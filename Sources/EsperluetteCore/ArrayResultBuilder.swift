/// Shared flat-array result builder reused across CSS rules, site routes, and site artifacts.
@resultBuilder
public enum ArrayResultBuilder<Element> {
    public static func buildBlock(_ parts: [Element]...) -> [Element] {
        parts.reduce(into: []) { $0.append(contentsOf: $1) }
    }

    public static func buildExpression(_ item: Element) -> [Element] { [item] }
    public static func buildExpression(_ items: [Element]) -> [Element] { items }
    public static func buildOptional(_ items: [Element]?) -> [Element] { items ?? [] }
    public static func buildEither(first items: [Element]) -> [Element] { items }
    public static func buildEither(second items: [Element]) -> [Element] { items }
    public static func buildArray(_ groups: [[Element]]) -> [Element] { groups.reduce(into: []) { $0 += $1 } }
}
