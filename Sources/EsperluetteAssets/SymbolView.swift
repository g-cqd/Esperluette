public import EsperluetteCore
public import EsperluetteHTML

/// SF Symbol rendering configuration matching `apple-docs`'s CoreGraphics vector extractor.
public struct SymbolKey: Sendable, Hashable {
    public let name: String
    public let weight: String
    public let scale: String

    public init(_ name: String, weight: String = "medium", scale: String = "small") {
        self.name = name
        self.weight = weight
        self.scale = scale
    }

    /// Stable filename-safe cache key (e.g. `arrow.up.right-medium-small`).
    public var cacheID: String {
        "\(name)-\(weight)-\(scale)"
    }
}

/// Cache of pre-extracted theme-neutral SVG strings (`fill="currentColor"`) keyed by ``SymbolKey``.
///
/// Works identically under `-apple-system`, self-hosted SF Pro, Inter, and Linux/Cloudflare CI
/// (avoiding `-apple-system`'s PUA tofu boxes).
public struct SymbolRegistry: Sendable, Hashable {
    public var svgs: [SymbolKey: String]

    public init(_ svgs: [SymbolKey: String] = [:]) {
        self.svgs = svgs
    }

    public mutating func register(_ key: SymbolKey, svg: String) {
        svgs[key] = svg
    }

    public func svg(for key: SymbolKey) -> String? {
        svgs[key]
    }
}

private enum SymbolRegistryKey: EnvironmentKey {
    static let defaultValue = SymbolRegistry()
}

extension EnvironmentValues {
    public var symbols: SymbolRegistry {
        get { self[SymbolRegistryKey.self] }
        set { self[SymbolRegistryKey.self] = newValue }
    }
}

/// Upward preference key recording every ``SymbolKey`` referenced during a build so on-demand
/// macOS extraction caches only the exact symbols used by the site.
public enum UsedSymbolsPreferenceKey: PreferenceKey {
    public static var defaultValue: Set<SymbolKey> { [] }

    public static func reduce(value: inout Set<SymbolKey>, nextValue: () -> Set<SymbolKey>) {
        value.formUnion(nextValue())
    }
}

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
