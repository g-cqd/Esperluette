# 01 · Hello World

The smallest working Esperluette site: **one Swift file, zero custom CSS, zero boilerplate**.

## What you learn
- Declaring a site entry point with `@main struct ...: Site`
- Configuring title, summary, and host with `SiteConfiguration(title:summary:host:)`
- Registering routes with `@Page("/")`
- Composing semantic HTML5 with `SiteShell`, `h1`, `p`, and `a`
- Getting `ThemeStyleSheet.base`, `sitemap.xml`, `robots.txt`, `llms.txt`, and `index.md` twins automatically

## Run
```sh
swift run Site build --output dist
swift run Site dev
```
