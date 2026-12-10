# 02 · Personal Card (Multi-Page + Typed AemiCSS)

Adds multiple routes, shared navigation powered by `@Environment(\.route)`, and a custom layered `AemiCSS` stylesheet with `@StyleTokens`.

## What you learn
- Sharing `SiteHeader` and `SiteFooter` across pages using `@Environment(\.route)` (`route.href`, `route.isActive`)
- Defining compile-time CSS classes with `@StyleTokens`
- Composing light/dark `AemiCSS` rules on `Layer(.overrides)` — unused rules are tree-shaken and class names compact in `--release`
- Grouping structured rows with `SiteLedgerSection`
- Auto-staging static files from `assets/` (zero `SiteArtifact` boilerplate)

## Run
```sh
swift run -c release Site build --output dist
swift run Site dev
```
