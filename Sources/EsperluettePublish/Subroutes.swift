public import EsperluetteCore

/// Compile-time parent-enforcing child route builder for `Page.children { ... }`.
/// Only accepts children whose `Child.Parent == Parent`.
@resultBuilder
public enum Subroutes<Parent: Page>: TypedRouteBuilder {
    public typealias ResultElement = SitePageEntry
    public typealias RequiredParent = Parent
}
