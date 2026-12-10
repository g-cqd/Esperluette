public import EsperluetteCore

/// Compile-time parent-enforcing child route builder for ``RouteNode``.
/// Only accepts children whose `Child.Parent == Parent`.
@resultBuilder
public enum ChildRouteBuilder<Parent: Page>: TypedRouteBuilder {
    public typealias ResultElement = SitePageEntry
    public typealias RequiredParent = Parent
}
