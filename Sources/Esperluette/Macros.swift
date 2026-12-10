/// Declares a top-level routable ``Page`` with a compile-time validated clean route path starting with `/`,
/// optional localization toggle, typed ``PageSection``, and optional redirect ``RouteAlias`` entries.
@attached(
    member,
    names: named(routePath),
    named(isLocalized),
    named(routeSection),
    named(routeAliases)
)
@attached(memberAttribute)
@attached(extension, conformances: Page)
public macro Page(
    _ routePath: StaticString,
    localized: Bool = true,
    section: PageSection = .pages,
    aliases: [RouteAlias] = []
) = #externalMacro(module: "EsperluetteMacros", type: "PageMacro")

/// Declares a nested child ``Page`` parented under `Parent`.
///
/// Pass a relative segment (e.g. `@Page("ats", parent: CVPage.self)`) to compose automatically under
/// `Parent.routePath` (and inherit `Parent`'s aliases via ``RouteAliasGenerator/inheritParentAliases``),
/// or pass an explicit leading `/` path (e.g. `@Page("/custom/ats", parent: CVPage.self)`) while preserving
/// the compile-time parent relationship.
@attached(
    member,
    names: named(routePath),
    named(isLocalized),
    named(routeSection),
    named(routeAliases),
    named(relativeRouteSegment),
    named(Parent)
)
@attached(memberAttribute)
@attached(extension, conformances: Page)
public macro Page<Parent: Page>(
    _ routePath: StaticString,
    parent: Parent.Type,
    localized: Bool = true,
    section: PageSection = .pages,
    aliases: [RouteAlias] = []
) = #externalMacro(module: "EsperluetteMacros", type: "PageMacro")

/// Declares a static HTTP error ``Page`` (e.g. `@Page(error: .notFound)` -> emits `404.html` without
/// leaking `.html` into Swift route literals, excludes the page from sitemaps and `llms.txt`, and
/// wires route-scoped CSP overrides automatically).
@attached(
    member,
    names: named(routePath),
    named(pageKind),
    named(isLocalized),
    named(routeSection)
)
@attached(memberAttribute)
@attached(extension, conformances: Page)
public macro Page(
    error status: ErrorPageStatus,
    localized: Bool = false
) = #externalMacro(module: "EsperluetteMacros", type: "PageMacro")

/// Declares a nested ``DynamicPage`` parented under `Parent` whose URL is supplied per instance via `route`.
@attached(
    member,
    names: named(routePath),
    named(routeSection),
    named(routeAliases),
    named(Parent)
)
@attached(memberAttribute)
public macro Page<Parent: Page>(
    parent: Parent.Type,
    section: PageSection = .pages,
    aliases: [RouteAlias] = []
) = #externalMacro(module: "EsperluetteMacros", type: "PageMacro")

/// Synthesizes strongly typed `static let` ``CSSClass`` properties for a namespace or component so
/// HTML class references and `AemiCSS` rules stay checked at compile time and compact cleanly in release.
@attached(member, names: arbitrary)
public macro StyleTokens(_ names: StaticString...) =
    #externalMacro(module: "EsperluetteMacros", type: "StyleTokensMacro")

/// Marks a ``View`` as a scoped Esperluette component: synthesizes deterministic `scopedClass`,
/// `part(_:)`, and `@dynamicMemberLookup` `parts` CSS classes, and conforms to ``AemiStyledComponent``
/// so co-located `@Style` sheets are automatically collected, compacted in release, and pruned when unused.
@attached(member, names: named(scopedClass), named(part), named(parts))
@attached(extension, conformances: AemiStyledComponent)
public macro Component() =
    #externalMacro(module: "EsperluetteMacros", type: "ComponentMacro")

/// Marks a co-located `static var style: StyleSheet` property on a ``@Component`` and bridges it
/// to `AemiStyledComponent.styleSheet` for automatic stylesheet collection.
@attached(peer, names: named(styleSheet))
public macro Style() =
    #externalMacro(module: "EsperluetteMacros", type: "StyleMacro")

/// SwiftUI-style `@Entry` macro for declaring custom ``EnvironmentValues`` entries without manual
/// ``EnvironmentKey`` boilerplate:
///
/// ```swift
/// extension EnvironmentValues {
///     @Entry var repos: [String: GitHubRepo] = [:]
/// }
/// ```
@attached(accessor)
@attached(peer, names: prefixed(__Key_))
public macro Entry() =
    #externalMacro(module: "EsperluetteMacros", type: "EntryMacro")
