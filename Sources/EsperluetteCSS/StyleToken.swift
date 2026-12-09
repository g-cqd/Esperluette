/// Strongly typed CSS class identifier shared between HTML views and ``CSSRule`` declarations.
///
/// In ``RenderMode/debug``, the semantic ``name`` is emitted verbatim for DevTools readability.
/// In ``RenderMode/release``, ``CSSLinker`` compacts non-preserved tokens deterministically to
/// short names (`a`, `b`, ..., `z`, `a0`, ...) across both HTML and CSS.
public struct StyleToken: Sendable, Hashable, CustomStringConvertible {
    /// Human-readable semantic class name (ASCII letters, digits, `-`, `_`).
    public let name: String

    /// When `true`, keeps ``name`` verbatim even in `--release` builds (for external hooks).
    public let preserveName: Bool

    public init(_ name: String, preserveName: Bool = false) {
        self.name = name
        self.preserveName = preserveName
    }

    public var description: String { name }

    /// Selector form (`.<name>`) for building compound CSS selectors.
    public var selector: String { ".\(name)" }
}
