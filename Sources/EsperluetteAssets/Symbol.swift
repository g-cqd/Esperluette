public import EsperluetteCore
public import EsperluetteHTML

/// Inline vector SF Symbol view rendered from ``EnvironmentValues/symbols``.
public struct Symbol: HTMLPrimitive {
    public typealias Body = Never

    public let key: SymbolKey
    public let decorative: Bool
    public let accessibilityLabel: String?

    public init(
        _ name: String,
        weight: String = "medium",
        scale: String = "small",
        accessibilityLabel: String? = nil
    ) {
        self.key = SymbolKey(name, weight: weight, scale: scale)
        self.decorative = accessibilityLabel == nil
        self.accessibilityLabel = accessibilityLabel
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        session.preferences.contribute(UsedSymbolsPreferenceKey.self, value: [key])
        guard let svg = scope.environment.symbols.svg(for: key) else { return }
        session.html.appendRaw(svg)
    }
}

extension HTMLCategoryNode {
    public func symbol(
        _ name: String,
        weight: String = "medium",
        scale: String = "small",
        accessibilityLabel: String? = nil
    ) -> Self {
        Self(entries + [.view(Symbol(name, weight: weight, scale: scale, accessibilityLabel: accessibilityLabel))])
    }

    public static func symbol(
        _ name: String,
        weight: String = "medium",
        scale: String = "small",
        accessibilityLabel: String? = nil
    ) -> Self {
        Self([]).symbol(name, weight: weight, scale: scale, accessibilityLabel: accessibilityLabel)
    }
}

/// Top-level v3 shorthand for embedding a pre-cached SF Symbol inline (valid inside Flow, Phrasing & `<a>`).
public func symbol(
    _ name: String,
    weight: String = "medium",
    scale: String = "small",
    accessibilityLabel: String? = nil
) -> HTMLInteractiveSafe {
    HTMLInteractiveSafe.symbol(name, weight: weight, scale: scale, accessibilityLabel: accessibilityLabel)
}
