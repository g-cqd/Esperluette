---
title: "Pages, Typed Routing & Aliases"
summary: "Compile-time validated @Page macros, .children subtrees, Pages(from:), and alias generators."
order: 2
category: "Routing"
---
Esperluette eliminates raw route strings and `.html` file extensions from Swift code.

## Unified `@Page` Macro

```swift
@Page("/about", aliases: ["/cv"])
struct AboutPage: Page { ... }

@Page("ats", parent: AboutPage.self)
struct ATSPage: Page { ... } // routePath == "/about/ats"

@Page(error: .notFound)
struct NotFoundPage: Page { ... } // emits 404.html, excluded from sitemaps
```

- Extensionless paths are validated at compile time (`.html`, trailing `/`, `//`, `?`, `#`, and whitespace are rejected).
- Relative child segments compose beneath `Parent.routePath`, and `Parent` is statically enforced inside `.children { ... }`.

## Parent-Checked Subtrees & Typed Links

```swift
@SiteRouteBuilder
func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
    HomePage()
    AboutPage()
        .children { ATSPage() }
    GuidesIndexPage()
        .children {
            Pages(from: GuidesStore.self) { GuideDetailPage(document: $0) }
        }
    NotFoundPage()
}
```

Use `SiteLink(to: AboutPage.self)`, `SiteLink(to: HomePage.self, anchor: .guides)`, `SiteNavLink(to: GuidesIndexPage.self)`, and `SiteBrandLink(mode: .chevronBack)` so every internal link, subtree `aria-current="page"`, and parent back-navigation target is checked by the Swift compiler.

## Aliases & Locale Prefixes

`SiteConfiguration.localePrefixStrategy` supports `.omitDefault` (unprefixed default locale) and `.always` (prefix every locale). Built-in `RouteAliasGenerator` rules (`.inheritParentAliases`, `.localePrefixes`, `.stripPrefix(_:)`) generate deterministic 301 redirects into `_redirects` and `_worker.js` while auditing duplicate routes and alias conflicts.
