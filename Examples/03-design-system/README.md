# 03 · Design System (@Component, @Style, ComponentStyle & @Entry)

Shows how to author reusable, self-styled components whose CSS is auto-collected only when rendered — and how consumers can restyle or replace a component through SwiftUI-style `@Entry` environment keys without forking it.

## What you learn
- Co-locating component markup and `AemiCSS` styles with `@Component` + `@Style` + `parts.<name>`
- Defining an overridable `ComponentStyle` protocol backed by `@Entry` on `extension EnvironmentValues`
- Switching a component's presentation for an entire site or subtree via `.environment(\.calloutStyle, ...)`
- Conditional classes via `.class(when:_:)` and horizontal browsing with `SiteScrollRail`
- Typed inline vector graphics via `SVGNode`

## Run
```sh
swift run -c release Site build --output dist
swift run Site dev
```
