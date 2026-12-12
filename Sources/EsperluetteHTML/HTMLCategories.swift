public import EsperluetteCore

/// Phantom-typed WHATWG HTML5 content-category container (`HTMLFlow`, `HTMLPhrasing`,
/// `HTMLInteractiveSafe`, `HTMLListItems`, etc.) with zero-overhead compile-time nesting checks.
public struct HTMLCategory<Tag: Sendable>: HTMLCategoryNode {
    public typealias Body = Never
    public let entries: [HTMLTreeEntry]

    public init(_ entries: [HTMLTreeEntry] = []) {
        self.entries = entries
    }

    public init(@HTMLCategoryBuilder<Self> _ content: () -> [HTMLTreeEntry]) {
        self.entries = content()
    }
}

public enum HTMLHeadTag: Sendable {}
public enum HTMLFlowTag: Sendable {}
public enum HTMLPhrasingTag: Sendable {}
public enum HTMLInteractiveSafeTag: Sendable {}
public enum HTMLListItemsTag: Sendable {}
public enum HTMLDescriptionItemsTag: Sendable {}
public enum HTMLTableContentTag: Sendable {}
public enum HTMLTableRowsTag: Sendable {}
public enum HTMLTableCellsTag: Sendable {}
public enum HTMLSelectOptionsTag: Sendable {}

public typealias HTMLHead = HTMLCategory<HTMLHeadTag>
public typealias HTMLHeadBuilder = HTMLCategoryBuilder<HTMLHead>

public typealias HTMLFlow = HTMLCategory<HTMLFlowTag>
public typealias HTMLFlowBuilder = HTMLCategoryBuilder<HTMLFlow>

public typealias HTMLPhrasing = HTMLCategory<HTMLPhrasingTag>
public typealias HTMLPhrasingBuilder = HTMLCategoryBuilder<HTMLPhrasing>

public typealias HTMLInteractiveSafe = HTMLCategory<HTMLInteractiveSafeTag>
public typealias HTMLInteractiveSafeBuilder = HTMLCategoryBuilder<HTMLInteractiveSafe>

public typealias HTMLListItems = HTMLCategory<HTMLListItemsTag>
public typealias HTMLListBuilder = HTMLCategoryBuilder<HTMLListItems>

public typealias HTMLDescriptionItems = HTMLCategory<HTMLDescriptionItemsTag>
public typealias HTMLDescriptionListBuilder = HTMLCategoryBuilder<HTMLDescriptionItems>

public typealias HTMLTableContent = HTMLCategory<HTMLTableContentTag>
public typealias HTMLTableBuilder = HTMLCategoryBuilder<HTMLTableContent>

public typealias HTMLTableRows = HTMLCategory<HTMLTableRowsTag>
public typealias HTMLTableRowBuilder = HTMLCategoryBuilder<HTMLTableRows>

public typealias HTMLTableCells = HTMLCategory<HTMLTableCellsTag>
public typealias HTMLTableCellBuilder = HTMLCategoryBuilder<HTMLTableCells>

public typealias HTMLSelectOptions = HTMLCategory<HTMLSelectOptionsTag>
public typealias HTMLSelectBuilder = HTMLCategoryBuilder<HTMLSelectOptions>

/// Single generic `@resultBuilder` powering all compile-time WHATWG HTML5 content categories.
@resultBuilder
public enum HTMLCategoryBuilder<Primary: HTMLCategoryNode> {
    public static func buildBlock(_ parts: [HTMLTreeEntry]...) -> [HTMLTreeEntry] {
        parts.flatMap(\.self)
    }

    public static func buildExpression(_ node: Primary) -> [HTMLTreeEntry] { node.entries }
    public static func buildExpression(_ nodes: [Primary]) -> [HTMLTreeEntry] { nodes.flatMap(\.entries) }
    public static func buildOptional(_ items: [HTMLTreeEntry]?) -> [HTMLTreeEntry] {
        ArrayResultBuilder.buildOptional(items)
    }

    public static func buildEither(first items: [HTMLTreeEntry]) -> [HTMLTreeEntry] {
        ArrayResultBuilder.buildEither(first: items)
    }

    public static func buildEither(second items: [HTMLTreeEntry]) -> [HTMLTreeEntry] {
        ArrayResultBuilder.buildEither(second: items)
    }

    public static func buildArray(_ groups: [[HTMLTreeEntry]]) -> [HTMLTreeEntry] {
        ArrayResultBuilder.buildArray(groups)
    }

    public static func buildLimitedAvailability(_ items: [HTMLTreeEntry]) -> [HTMLTreeEntry] {
        ArrayResultBuilder.buildLimitedAvailability(items)
    }
}

/// Marker protocol for phantom tags whose HTML category accepts inline text, SVG, and
/// non-interactive phrasing children.
public protocol HTMLTextBearingTag: Sendable {}
extension HTMLFlowTag: HTMLTextBearingTag {}
extension HTMLPhrasingTag: HTMLTextBearingTag {}
extension HTMLInteractiveSafeTag: HTMLTextBearingTag {}

/// Marker protocol for categories that accept inline text, SVG, and non-interactive phrasing children.
public protocol HTMLTextBearingCategory: HTMLCategoryNode {}
extension HTMLCategory: HTMLTextBearingCategory where Tag: HTMLTextBearingTag {}

extension HTMLCategoryBuilder where Primary: HTMLTextBearingCategory {
    public static func buildExpression(_ svg: SVGNode) -> [HTMLTreeEntry] { [.svg(svg)] }
    public static func buildExpression(_ text: Text) -> [HTMLTreeEntry] { [.text(text.value)] }
    public static func buildExpression(_ obf: ObfuscatedText) -> [HTMLTreeEntry] { [.view(obf)] }
    public static func buildExpression(_ literal: String) -> [HTMLTreeEntry] { [.text(.verbatim(literal))] }
    public static func buildExpression(_ value: HTMLTextValue) -> [HTMLTreeEntry] { [.text(value)] }
}

extension HTMLCategoryBuilder where Primary == HTMLInteractiveSafe {
    public static func buildExpression<V: HTMLInteractiveSafeView>(_ view: V) -> [HTMLTreeEntry] { [.view(view)] }
}

extension HTMLCategoryBuilder where Primary == HTMLPhrasing {
    public static func buildExpression<V: HTMLPhrasingView>(_ view: V) -> [HTMLTreeEntry] { [.view(view)] }
    public static func buildExpression(_ node: HTMLInteractiveSafe) -> [HTMLTreeEntry] { node.entries }
}

extension HTMLCategoryBuilder where Primary == HTMLFlow {
    public static func buildExpression(_ entries: [HTMLTreeEntry]) -> [HTMLTreeEntry] { entries }
    public static func buildExpression(_ node: HTMLPhrasing) -> [HTMLTreeEntry] { node.entries }
    public static func buildExpression<V: View>(_ view: V) -> [HTMLTreeEntry] { [.view(view)] }
    public static func buildExpression(_ node: HTMLInteractiveSafe) -> [HTMLTreeEntry] { node.entries }
}

extension HTMLCategoryBuilder where Primary == HTMLTableContent {
    public static func buildExpression(_ node: HTMLTableRows) -> [HTMLTreeEntry] { node.entries }
}

/// Scopes an ``EnvironmentValues`` mutation over an ``HTMLFlow`` subtree.
public func withEnvironment(
    _ mutation: @escaping @Sendable (inout EnvironmentValues) -> Void,
    @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
) -> HTMLFlow {
    HTMLFlow([.environment(mutation: mutation, children: content())])
}

/// Embeds trusted raw HTML alongside an optional Markdown fallback twin.
public func rawHTML(_ html: String, markdownFallback: String = "") -> HTMLFlow {
    HTMLFlow([.rawHTML(html, markdownFallback: markdownFallback)])
}
