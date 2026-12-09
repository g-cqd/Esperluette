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
