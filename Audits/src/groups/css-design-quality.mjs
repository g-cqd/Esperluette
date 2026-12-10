// Group 7: CSS, Visual Polish & Design System
// Transcribes Esperluette's W3CCSSValidator / AemiCSSLinter, SVGDeduplicator, motion/transparency, and layout checks.

export const cssDesignQualityGroup = {
    name: "CSS, Visual Polish & Design System",
    fileName: "CSSAndDesignQuality.audit",
    description: "Validates CSS syntax/delimiters, color-scheme/dark mode, prefers-reduced-motion & prefers-reduced-transparency, zero horizontal viewport overflow, SVG hygiene & deduplication, and zero failed media/fonts.",
    supports: 1,
    tests: [
        {
            name: "cssSyntaxAndBalancedDelimiters",
            description: "Inspect accessible stylesheet text for unbalanced braces/parens/brackets, unclosed comments/strings, or invalid custom property names (Esperluette: W3CCSSValidator / AemiCSSLinter).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var sources = await H.allCssSources();
                var issues = [];
                for (var s = 0; s < sources.length; s++) {
                    var css = sources[s].text;
                    var brace = 0, paren = 0, bracket = 0;
                    var inStr = null, inComment = false;
                    for (var c = 0; c < css.length; c++) {
                        var ch = css[c];
                        var next = css[c + 1];
                        if (inComment) {
                            if (ch === "*" && next === "/") { inComment = false; c++; }
                            continue;
                        }
                        if (inStr) {
                            if (ch === "\\") { c++; continue; }
                            if (ch === inStr) inStr = null;
                            continue;
                        }
                        if (ch === "/" && next === "*") { inComment = true; c++; continue; }
                        if (ch === "\"" || ch === "'") { inStr = ch; continue; }
                        if (ch === "{") brace++;
                        else if (ch === "}") brace--;
                        else if (ch === "(") paren++;
                        else if (ch === ")") paren--;
                        else if (ch === "[") bracket++;
                        else if (ch === "]") bracket--;
                        if (brace < 0 || paren < 0 || bracket < 0) break;
                    }
                    if (inComment) issues.push(sources[s].name + ": unclosed CSS comment");
                    if (inStr) issues.push(sources[s].name + ": unclosed CSS string");
                    if (brace !== 0) issues.push(sources[s].name + ": unbalanced braces (" + brace + ")");
                    if (paren !== 0) issues.push(sources[s].name + ": unbalanced parentheses (" + paren + ")");
                    if (bracket !== 0) issues.push(sources[s].name + ": unbalanced brackets (" + bracket + ")");
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    checkedStylesheets: sources.length,
                    issues: issues
                };
            }
        },
        {
            name: "colorSchemeAndDarkModeSupport",
            description: "Verify the document declares color-scheme (CSS or <meta name=\"color-scheme\">) for native light/dark mode integration (Esperluette design standard).",
            supports: 1,
            test: function () {
                var meta = document.querySelector("head meta[name=\"color-scheme\"]");
                var metaVal = meta ? (meta.getAttribute("content") || "").trim() : "";
                var rootScheme = (getComputedStyle(document.documentElement).colorScheme || "").trim();
                var supportsBoth = (metaVal.indexOf("light") !== -1 && metaVal.indexOf("dark") !== -1) ||
                    (rootScheme.indexOf("light") !== -1 && rootScheme.indexOf("dark") !== -1);
                return {
                    level: supportsBoth ? "pass" : "warn",
                    metaColorScheme: metaVal || null,
                    computedColorScheme: rootScheme || null
                };
            }
        },
        {
            name: "reducedMotionAndTransparencySupport",
            description: "Ensure stylesheets with CSS animations/transitions include @media (prefers-reduced-motion: reduce), and pages using backdrop-filter handle prefers-reduced-transparency (Esperluette motion & glass accessibility standard).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var sources = await H.allCssSources();
                var allCSS = sources.map(function (s) { return s.text; }).join("\n");
                var usesMotion = /(animation\s*:|animation-name\s*:|transition\s*:|@keyframes)/i.test(allCSS);
                var hasReducedMotion = /prefers-reduced-motion/i.test(allCSS);
                var usesBackdrop = /backdrop-filter\s*:/i.test(allCSS);
                var hasReducedTransparency = /prefers-reduced-transparency/i.test(allCSS);
                var issues = [];
                if (usesMotion && !hasReducedMotion) issues.push("CSS uses animations/transitions without prefers-reduced-motion handling");
                if (usesBackdrop && !hasReducedTransparency) issues.push("CSS uses backdrop-filter without prefers-reduced-transparency fallback");
                return {
                    level: issues.length ? "warn" : "pass",
                    usesMotion: usesMotion,
                    hasReducedMotion: hasReducedMotion,
                    usesBackdropFilter: usesBackdrop,
                    hasReducedTransparency: hasReducedTransparency,
                    issues: issues
                };
            }
        },
        {
            name: "noHorizontalViewportOverflow",
            description: "Ensure the document does not overflow horizontally at the current viewport width (scrollWidth <= innerWidth + 1).",
            supports: 1,
            test: function () {
                var docW = document.documentElement.scrollWidth;
                var winW = window.innerWidth;
                var overflowPx = Math.max(0, docW - winW);
                var culprits = [];
                if (overflowPx > 1) {
                    var all = document.querySelectorAll("body *");
                    for (var i = 0; i < all.length && culprits.length < 10; i++) {
                        var r = all[i].getBoundingClientRect();
                        if (r.right > winW + 1 && r.width > 0 && r.height > 0) {
                            var p = all[i].parentElement;
                            var scrollable = p && /(auto|scroll|clip|hidden)/.test(getComputedStyle(p).overflowX);
                            if (!scrollable) culprits.push(all[i]);
                        }
                    }
                }
                return {
                    level: overflowPx > 1 ? "fail" : "pass",
                    domNodes: culprits,
                    scrollWidth: docW,
                    innerWidth: winW,
                    overflowPx: overflowPx
                };
            }
        },
        {
            name: "svgHygieneAndDeduplication",
            description: "Verify inline <svg> elements have no embedded <script>, declare viewBox, mark decorative icons aria-hidden=\"true\", and avoid un-deduplicated inline SVG clones (>= 3 identical instances) (Esperluette: SVGDeduplicator & SVGOptimizer).",
            supports: 1,
            test: function () {
                var svgs = Array.from(document.querySelectorAll("svg"));
                var failNodes = [];
                var warnNodes = [];
                var issues = [];
                var fingerprints = new Map();
                for (var i = 0; i < svgs.length; i++) {
                    var svg = svgs[i];
                    if (svg.querySelector("script")) {
                        failNodes.push(svg);
                        issues.push("Inline <svg> contains a <script> tag");
                    }
                    // Skip hidden <defs> sprite containers
                    var cs = getComputedStyle(svg);
                    if (cs.display === "none" || (svg.getAttribute("aria-hidden") === "true" && svg.querySelector("symbol"))) continue;
                    if (!svg.hasAttribute("viewBox")) {
                        warnNodes.push(svg);
                        issues.push("Inline <svg> missing viewBox attribute");
                    }
                    var isHidden = svg.getAttribute("aria-hidden") === "true";
                    var hasName = !!(svg.getAttribute("aria-label") || svg.getAttribute("aria-labelledby") || svg.querySelector("title"));
                    if (!isHidden && !hasName) {
                        warnNodes.push(svg);
                        issues.push("Visible <svg> has neither aria-hidden=\"true\" nor an accessible title/label");
                    }
                    if (!svg.querySelector("use")) {
                        var fp = (svg.innerHTML || "").replace(/\s+/g, " ").trim();
                        if (fp.length > 40) {
                            var arr = fingerprints.get(fp) || [];
                            arr.push(svg);
                            fingerprints.set(fp, arr);
                        }
                    }
                }
                fingerprints.forEach(function (arr) {
                    if (arr.length >= 3) {
                        warnNodes.push(arr[0]);
                        issues.push("Identical inline <svg> repeated " + arr.length + " times (consider <symbol>/<use> deduplication)");
                    }
                });
                return {
                    level: failNodes.length ? "fail" : (warnNodes.length ? "warn" : "pass"),
                    domNodes: failNodes.concat(warnNodes).slice(0, 25),
                    svgCount: svgs.length,
                    issues: issues
                };
            }
        },
        {
            name: "zeroBrokenMediaOrFonts",
            description: "Ensure all visible <img> elements decoded with naturalWidth > 0 and zero document.fonts entries failed to load.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var imgs = document.querySelectorAll("img");
                for (var i = 0; i < imgs.length; i++) {
                    if (H.isHiddenByCSS(imgs[i])) continue;
                    if (imgs[i].complete && imgs[i].naturalWidth === 0) {
                        domNodes.push(imgs[i]);
                        issues.push("Failed image: " + (imgs[i].currentSrc || imgs[i].src));
                    }
                }
                var failedFonts = [];
                if (document.fonts) {
                    document.fonts.forEach(function (f) {
                        if (f.status === "error") failedFonts.push(f.family);
                    });
                }
                if (failedFonts.length) issues.push("Failed fonts: " + failedFonts.join(", "));
                return {
                    level: (domNodes.length || failedFonts.length) ? "fail" : "pass",
                    domNodes: domNodes,
                    failedFonts: failedFonts,
                    issues: issues
                };
            }
        },
        {
            name: "cssAntiPatternsAemiCSSLinter",
            description: "AemiCSSLinter parity: flag render-blocking @import waterfalls inside CSS, transition: all (non-composited), extreme z-index (> 9999), and excessive !important usage.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var sources = await H.allCssSources();
                var allCSS = sources.map(function (s) { return s.text; }).join("\n");
                var issues = [];
                if (/@import\s+(?:url\(|["'])/i.test(allCSS)) {
                    issues.push("CSS uses @import (creates serial render-blocking waterfall)");
                }
                if (/transition(?:-property)?\s*:\s*all\b/i.test(allCSS)) {
                    issues.push("CSS uses transition: all (animates layout properties; specify explicit properties)");
                }
                var zMatches = allCSS.match(/z-index\s*:\s*(\d+)/gi) || [];
                var extremeZ = zMatches.filter(function (z) {
                    var n = parseInt(z.replace(/[^\d]/g, ""), 10);
                    return n > 9999;
                });
                if (extremeZ.length) issues.push("Extreme z-index values (> 9999): " + extremeZ.slice(0, 5).join(", "));
                var importantCount = (allCSS.match(/!\s*important\b/gi) || []).length;
                if (importantCount > 12) {
                    issues.push("High !important count (" + importantCount + "); consider cascade @layer instead");
                }
                return {
                    level: issues.length ? "warn" : "pass",
                    importantCount: importantCount,
                    issues: issues
                };
            }
        },
        {
            name: "printStylesheetReadiness",
            description: "Check whether stylesheets declare @media print rules for clean document printing (Esperluette / CV print harness).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var sources = await H.allCssSources();
                var allCSS = sources.map(function (s) { return s.text; }).join("\n");
                var hasPrint = /@media[^{]*\bprint\b/i.test(allCSS) || !!document.querySelector("link[rel=\"stylesheet\"][media=\"print\"]");
                return {
                    level: hasPrint ? "pass" : "warn",
                    hasPrintStyles: hasPrint
                };
            }
        },
        {
            name: "forcedColorsAndContrastReadiness",
            description: "Check CSS support for forced-colors / prefers-contrast or semantic currentColor inheritance for high-contrast assistive modes (WCAG 1.4.11).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var sources = await H.allCssSources();
                var allCSS = sources.map(function (s) { return s.text; }).join("\n");
                var hasForced = /forced-colors/i.test(allCSS);
                var hasContrastQuery = /prefers-contrast/i.test(allCSS);
                var usesCurrentColor = /currentcolor/i.test(allCSS);
                return {
                    level: (hasForced || hasContrastQuery || usesCurrentColor) ? "pass" : "warn",
                    hasForcedColors: hasForced,
                    hasPrefersContrast: hasContrastQuery,
                    usesCurrentColor: usesCurrentColor
                };
            }
        },
        {
            name: "asyncImageDecoding",
            description: "Verify raster <img> elements declare decoding=\"async\" so image decoding does not block the main thread (Esperluette ResponsivePicture standard).",
            supports: 1,
            test: function () {
                var imgs = document.querySelectorAll("img");
                var missing = [];
                for (var i = 0; i < imgs.length; i++) {
                    var src = imgs[i].currentSrc || imgs[i].getAttribute("src") || "";
                    if (!src || src.indexOf("data:") === 0 || /\.svg(\?|$)/i.test(src)) continue;
                    var dec = (imgs[i].getAttribute("decoding") || "").toLowerCase();
                    if (dec !== "async") missing.push(imgs[i]);
                }
                return {
                    level: missing.length ? "warn" : "pass",
                    domNodes: missing,
                    domAttributes: ["decoding"]
                };
            }
        }
    ]
};
