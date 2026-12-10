/// Declares a routable ``Page`` with a compile-time validated route path starting with `/`.
@attached(member, names: named(routePath))
@attached(extension, conformances: Page)
public macro Page(_ routePath: StaticString) =
    #externalMacro(module: "EsperluetteMacros", type: "PageMacro")

/// Synthesizes strongly typed `static let` ``StyleToken`` properties for a component so HTML class
/// references and ``CSSRule`` declarations stay checked at compile time and compact cleanly in release.
@attached(member, names: arbitrary)
public macro StyleTokens(_ names: StaticString...) =
    #externalMacro(module: "EsperluetteMacros", type: "StyleTokensMacro")

/// Marks a ``View`` as a scoped Esperluette v3 component: synthesizes deterministic `scopedClass`
/// and `part(_:)` CSS classes and conforms to ``AemiStyledComponent`` so co-located `@Style`
/// sheets are automatically collected during rendering, compacted in release, and pruned when unused.
@attached(member, names: named(scopedClass), named(part))
@attached(extension, conformances: AemiStyledComponent)
public macro Component() =
    #externalMacro(module: "EsperluetteMacros", type: "ComponentMacro")

/// Marks a co-located `static var style: StyleSheet` property on a ``@Component`` and bridges it
/// to `AemiStyledComponent.styleSheet` for automatic stylesheet collection.
@attached(peer, names: named(styleSheet))
public macro Style() =
    #externalMacro(module: "EsperluetteMacros", type: "StyleMacro")
