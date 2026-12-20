#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP_BASE="${TMPDIR:-/tmp}/esperluette-examples-verify"
mkdir -p "$TMP_BASE"
rm -rf "$TMP_BASE"/dist-*

if [ "$#" -gt 0 ]; then
  examples=("$@")
else
  examples=(
    "01-hello-world"
    "02-personal-card"
    "03-design-system"
    "04-markdown-blog"
    "05-bilingual-studio"
  )
fi

for name in "${examples[@]}"; do
  dir="$ROOT/Examples/$name"
  scratch="$TMP_BASE/build-$name"
  out="$TMP_BASE/dist-$name"
  echo "==> Building & running Examples/$name"
  (
    cd "$dir"
    swift run --scratch-path "$scratch" Site build --output "$out"
  )
  test -f "$out/index.html"
  test -f "$out/sitemap.xml"
  test -f "$out/robots.txt"
  test -f "$out/llms.txt"
done

# Spot-check example-specific outputs for whichever examples ran
for name in "${examples[@]}"; do
  case "$name" in
    02-personal-card)
      test -f "$TMP_BASE/dist-02-personal-card/about/index.html"
      test -f "$TMP_BASE/dist-02-personal-card/assets/badge.svg"
      ;;
    03-design-system)
      test -f "$TMP_BASE/dist-03-design-system/minimal/index.html"
      ;;
    04-markdown-blog)
      test -f "$TMP_BASE/dist-04-markdown-blog/feed.xml"
      test -f "$TMP_BASE/dist-04-markdown-blog/atom.xml"
      test -f "$TMP_BASE/dist-04-markdown-blog/search-index.json"
      test -f "$TMP_BASE/dist-04-markdown-blog/posts/typed-static-sites/index.html"
      test -f "$TMP_BASE/dist-04-markdown-blog/tags/swift/index.html"
      test ! -f "$TMP_BASE/dist-04-markdown-blog/posts/wip-draft/index.html"
      ;;
    05-bilingual-studio)
      test -f "$TMP_BASE/dist-05-bilingual-studio/fr/index.html"
      test -f "$TMP_BASE/dist-05-bilingual-studio/fr/projects/index.html"
      test -f "$TMP_BASE/dist-05-bilingual-studio/contact/index.html"
      test -f "$TMP_BASE/dist-05-bilingual-studio/assets/hero.svg"
      test -f "$TMP_BASE/dist-05-bilingual-studio/.well-known/api-catalog"
      test -f "$TMP_BASE/dist-05-bilingual-studio/_headers"
      ;;
  esac
done

echo "OK: Verified ${#examples[@]} Esperluette example(s) with 0 SiteAuditor findings!"

if [ "$#" -eq 0 ] && [ -d "$ROOT/Examples/06-ampersand-live-board" ]; then
  echo "==> Building & verifying Examples/06-ampersand-live-board"
  (
    cd "$ROOT/Examples/06-ampersand-live-board"
    swift run --scratch-path "$TMP_BASE/build-06-ampersand-live-board" App --verify
  )
fi

if [ "$#" -eq 0 ] && [ -d "$ROOT/DocsSite" ]; then
  echo "==> Building & verifying DocsSite"
  docs_out="$TMP_BASE/dist-docs-site"
  (
    cd "$ROOT/DocsSite"
    swift run --scratch-path "$TMP_BASE/build-docs-site" Site build --output "$docs_out"
  )
  test -f "$docs_out/.nojekyll"
  test -f "$docs_out/index.html"
  test -f "$docs_out/fr/index.html"
  test -f "$docs_out/guides/index.html"
  test -f "$docs_out/guides/01-getting-started/index.html"
  test -f "$docs_out/guides/03-data-providers-and-stores/index.html"
  test -f "$docs_out/guides/07-ampersand-reactivity/index.html"
  test -f "$docs_out/guides/08-ampersand-lists-and-streaming/index.html"
  test -f "$docs_out/guides/09-ampersand-sync-security-and-binary/index.html"
  test -f "$docs_out/guides/10-comparisons-and-benchmarks/index.html"
  test -f "$docs_out/architecture/index.html"
  test -f "$docs_out/404.html"
  test -f "$docs_out/docs/index.html"
  test -f "$docs_out/en/index.html"
  grep -q 'href="/Esperluette/guides/"' "$docs_out/index.html"
  grep -q 'url=/Esperluette/guides/' "$docs_out/docs/index.html"
  echo "OK: Verified DocsSite with 0 SiteAuditor findings!"
fi

rm -rf "$TMP_BASE"/dist-*
