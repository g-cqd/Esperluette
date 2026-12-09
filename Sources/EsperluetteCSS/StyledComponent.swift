public import EsperluetteCore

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
public enum UsedTokensPreferenceKey: SetPreferenceKey {
    public typealias Element = StyleToken
}
