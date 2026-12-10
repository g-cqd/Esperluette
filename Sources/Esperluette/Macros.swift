/// Declares a routable ``Page`` with a compile-time validated route path starting with `/`,
/// optional localization toggle, and optional sitemap section name.
@attached(member, names: named(routePath), named(isLocalized), named(routeSection))
@attached(memberAttribute)
@attached(extension, conformances: Page)
public macro Page(
    _ routePath: StaticString,
    localized: Bool = true,
    section: StaticString = "pages"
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
