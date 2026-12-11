---
title: "Pages, Typed Routing & Aliases"
summary: "Compile-time validated @Page macros, .children subtrees, Pages(from:), and alias generators."
order: 2
category: "Routing"
---
Esperluette eliminates raw route strings and `.html` file extensions from Swift code. Routes, parent-child relationships, section anchors, and redirects are all checked at compile time.

## Unified `@Page` Macro

| Form | Example | Behavior |
| --- | --- | --- |
| Top-level page | `@Page("/about", aliases: ["/cv"])` | Clean URL `/about/index.html`, validated extensionless |
| Relative child | `@Page("ats", parent: CVPage.self)` | Composes `/about/ats` and binds `Parent == CVPage` |
| Dynamic child | `@Page(parent: GuidesIndexPage.self)` | Pairs with `DynamicPage` (`Route: SiteRoute`) |
| HTTP error page | `@Page(error: .notFound)` | Emits `404.html`, excluded from sitemaps & `llms.txt` |

```swift
@Page("/about", aliases: ["/cv"])
struct AboutPage: Page {
    var metadata: PageMetadata { ... }
    var body: some View { ... }
}

@Page("ats", parent: AboutPage.self)
struct ATSPage: Page { ... } // routePath == "/about/ats"

@Page(error: .notFound)
struct NotFoundPage: Page { ... } // emits 404.html
```

> **Compile-time diagnostics:** `@Page` rejects `.html`/`.htm` extensions, trailing slashes on non-root paths, double slashes (`//`), query strings, fragments, and whitespace before compilation finishes.

## Parent-Checked Subtrees

Mount nested hierarchies directly on a parent page with `.children { ... }` and expand collections with `Pages(from:)`:

```swift
@SiteRouteBuilder
func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
    HomePage()
    AboutPage()
        .children {
            ATSPage()
        }
    GuidesIndexPage()
        .children {
            Pages(from: GuidesStore.self) { doc in
                GuideDetailPage(document: doc)
            }
        }
    NotFoundPage()
}
```

### Static Guarantees

- Mounting `ATSPage` (`Parent == AboutPage`) at the site root or beneath `GuidesIndexPage` fails to compile.
- `RouteSubtree` automatically propagates ordered `NavigationCrumb` ancestors into every descendant's `RouteContext`.

## Typed Links, Anchors & Navigation

Use `SiteLink`, `SiteNavLink`, `SiteBrandLink`, and `SiteBreadcrumbs` so internal links cannot drift:

```swift
SiteNavLink(to: GuidesIndexPage.self) { Text(.navGuides) }
SiteLink(to: HomePage.self, anchor: .quickstart) { "Quick Start" }
SiteBrandLink(mode: .chevronBack) { "Esperluette" }
```

- `SiteNavLink` sets `aria-current="page"` automatically for exact matches and nested descendants (while exact-matching `"/"`).
- `SiteBrandLink` defaults to `target: .parent`, navigating one level up on nested pages.

## Aliases & Locale Prefixes

`SiteConfiguration.localePrefixStrategy` supports `.omitDefault` (clean default locale URLs such as `/guides`) and `.always` (`/en/guides`, `/fr/guides`). Built-in `RouteAliasGenerator` rules:

- `.inheritParentAliases`: propagates ancestor aliases onto nested descendants (`/about` alias `/cv` + child `ats` produces `/cv/ats`, `/en/cv/ats`, `/fr/cv/ats`).
- `.localePrefixes`: ensures every localized and unlocalized path accepts any supported locale prefix via 301 redirects.
- `.stripPrefix("/lab")`: emits shorthand redirects such as `/lab/pasitea` to `/pasitea`.

Next, connect local folders and remote APIs in [Data Providers & Site Stores](/guides/03-data-providers-and-stores).
