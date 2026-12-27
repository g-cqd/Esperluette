public import AemiCSS
public import EsperluetteCore

/// Protocol for a ``Page`` that contributes a typed `AemiCSS.StyleSheet` directly alongside its
/// view tree without emitting inline `<style>` tags.
///
/// Any ``Page`` may declare `var styleSheet: StyleSheet?` (defaulting to `nil` via the `Page`
/// extension below) or adopt ``StyledPage`` explicitly; ``PageRenderer`` collects the stylesheet
/// during the probe pass and ``SiteBuilder`` merges it into the site's optimized external CSS
/// bundle (100% `csp.no-inline-style` compliant).
public protocol StyledPage: Page {
    /// Optional per-page `AemiCSS.StyleSheet` merged into the page's external CSS bundle.
    var styleSheet: StyleSheet? { get }
}

extension Page {
    /// Optional per-page `AemiCSS.StyleSheet` merged into the external CSS bundle (defaults to `nil`).
    public var styleSheet: StyleSheet? { nil }
}
