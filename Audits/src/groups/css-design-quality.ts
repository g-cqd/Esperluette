import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 7: CSS, Visual Polish & Design System (10 checks)
 * Parity with Esperluette W3CCSSValidator / AemiCSSLinter, SVGDeduplicator, motion/contrast, and layout checks.
 */
export const cssDesignQualityGroup: AuditGroupSpec = {
    name: "CSS, Visual Polish & Design System",
    fileName: "CSSAndDesignQuality.audit",
    description:
        "Validates CSS syntax/delimiters, color-scheme/dark mode, prefers-reduced-motion & prefers-reduced-transparency, zero horizontal overflow, SVG hygiene & deduplication, zero broken media/fonts, AemiCSSLinter anti-patterns, print styles, forced-colors, and async image decoding.",
    supports: 1,
    tests: [
        {
            name: "cssSyntaxAndBalancedDelimiters",
            description: "Inspect accessible stylesheet text for unbalanced braces/parens/brackets and unclosed comments/strings (Esperluette: W3CCSSValidator).",
            supports: 1,
            test: async () => {
                const sources = await WebInspectorAudit.H.allCssSources();
                const issues: string[] = [];
                for (const src of sources) {
                    const css = src.text;
                    let brace = 0;
                    let paren = 0;
                    let bracket = 0;
                    let inStr: string | null = null;
                    let inComment = false;
                    for (let c = 0; c < css.length; c++) {
                        const ch = css[c];
                        const next = css[c + 1];
                        if (inComment) {
                            if (ch === "*" && next === "/") {
                                inComment = false;
                                c++;
                            }
                            continue;
                        }
                        if (inStr) {
                            if (ch === "\\") {
                                c++;
                                continue;
                            }
                            if (ch === inStr) inStr = null;
                            continue;
                        }
                        if (ch === "/" && next === "*") {
                            inComment = true;
                            c++;
                            continue;
                        }
                        if (ch === "\"" || ch === "'") {
                            inStr = ch;
                            continue;
                        }
                        if (ch === "{") brace++;
                        else if (ch === "}") brace--;
                        else if (ch === "(") paren++;
                        else if (ch === ")") paren--;
                        else if (ch === "[") bracket++;
                        else if (ch === "]") bracket--;
                        if (brace < 0 || paren < 0 || bracket < 0) break;
                    }
                    if (inComment) issues.push(src.name + ": unclosed CSS comment");
                    if (inStr) issues.push(src.name + ": unclosed CSS string");
                    if (brace !== 0) issues.push(src.name + ": unbalanced braces (" + brace + ")");
                    if (paren !== 0) issues.push(src.name + ": unbalanced parentheses (" + paren + ")");
                    if (bracket !== 0) issues.push(src.name + ": unbalanced brackets (" + bracket + ")");
                }
                return { level: issues.length ? "fail" : "pass", checkedStylesheets: sources.length, issues };
            }
        },
        {
            name: "colorSchemeAndDarkModeSupport",
            description: "Verify the document declares light/dark color-scheme for native dark mode integration (Esperluette design standard).",
            supports: 1,
            test: () => {
                const metaVal = (document.querySelector("head meta[name='color-scheme']")?.getAttribute("content") || "").trim();
                const rootScheme = (getComputedStyle(document.documentElement).colorScheme || "").trim();
                const supportsBoth =
                    (metaVal.includes("light") && metaVal.includes("dark")) ||
                    (rootScheme.includes("light") && rootScheme.includes("dark"));
                return { level: supportsBoth ? "pass" : "warn", metaColorScheme: metaVal || null, computedColorScheme: rootScheme || null };
            }
        },
        {
            name: "reducedMotionAndTransparencySupport",
            description: "Ensure stylesheets with animations/transitions handle prefers-reduced-motion, and backdrop-filter handles prefers-reduced-transparency.",
            supports: 1,
            test: async () => {
                const allCSS = await WebInspectorAudit.H.allCssText();
                const usesMotion = /(animation\s*:|animation-name\s*:|transition\s*:|@keyframes)/i.test(allCSS);
                const hasReducedMotion = /prefers-reduced-motion/i.test(allCSS);
                const usesBackdropFilter = /backdrop-filter\s*:/i.test(allCSS);
                const hasReducedTransparency = /prefers-reduced-transparency/i.test(allCSS);
                const issues: string[] = [];
                if (usesMotion && !hasReducedMotion) issues.push("CSS uses animations/transitions without prefers-reduced-motion handling");
                if (usesBackdropFilter && !hasReducedTransparency) {
                    issues.push("CSS uses backdrop-filter without prefers-reduced-transparency fallback");
                }
                return {
                    level: issues.length ? "warn" : "pass",
                    usesMotion,
                    hasReducedMotion,
                    usesBackdropFilter,
                    hasReducedTransparency,
                    issues
                };
            }
        },
        {
            name: "noHorizontalViewportOverflow",
            description: "Ensure the document does not overflow horizontally at the current viewport width (scrollWidth <= innerWidth + 1).",
            supports: 1,
            test: () => {
                const scrollWidth = document.documentElement.scrollWidth;
                const innerWidth = window.innerWidth;
                const overflowPx = Math.max(0, scrollWidth - innerWidth);
                const culprits: Element[] = [];
                if (overflowPx > 1) {
                    for (const el of document.querySelectorAll("body *")) {
                        if (culprits.length >= 10) break;
                        const r = el.getBoundingClientRect();
                        if (r.right > innerWidth + 1 && r.width > 0 && r.height > 0) {
                            const p = el.parentElement;
                            if (!p || !/(auto|scroll|clip|hidden)/.test(getComputedStyle(p).overflowX)) culprits.push(el);
                        }
                    }
                }
                return { level: overflowPx > 1 ? "fail" : "pass", domNodes: culprits, scrollWidth, innerWidth, overflowPx };
            }
        },
        {
            name: "svgHygieneAndDeduplication",
            description: "Verify inline <svg> elements have no <script>, declare viewBox, mark decorative icons aria-hidden='true', and avoid >= 3 un-deduplicated inline clones (Esperluette: SVGDeduplicator).",
            supports: 1,
            test: () => {
                const svgs = Array.from(document.querySelectorAll("svg"));
                const failNodes: Element[] = [];
                const warnNodes: Element[] = [];
                const issues: string[] = [];
                const fingerprints = new Map<string, Element[]>();
                for (const svg of svgs) {
                    if (svg.querySelector("script")) {
                        failNodes.push(svg);
                        issues.push("Inline <svg> contains a <script> tag");
                    }
                    if (getComputedStyle(svg).display === "none" || (svg.getAttribute("aria-hidden") === "true" && svg.querySelector("symbol"))) {
                        continue;
                    }
                    if (!svg.hasAttribute("viewBox")) {
                        warnNodes.push(svg);
                        issues.push("Inline <svg> missing viewBox attribute");
                    }
                    const isHidden = svg.getAttribute("aria-hidden") === "true";
                    const hasName = Boolean(svg.getAttribute("aria-label") || svg.getAttribute("aria-labelledby") || svg.querySelector("title"));
                    if (!isHidden && !hasName) {
                        warnNodes.push(svg);
                        issues.push("Visible <svg> has neither aria-hidden='true' nor an accessible title/label");
                    }
                    if (!svg.querySelector("use")) {
                        const fp = (svg.innerHTML || "").replace(/\s+/g, " ").trim();
                        if (fp.length > 40) {
                            const arr = fingerprints.get(fp) || [];
                            arr.push(svg);
                            fingerprints.set(fp, arr);
                        }
                    }
                }
                for (const arr of fingerprints.values()) {
                    if (arr.length >= 3) {
                        warnNodes.push(arr[0]);
                        issues.push("Identical inline <svg> repeated " + arr.length + " times (consider <symbol>/<use> deduplication)");
                    }
                }
                return {
                    level: failNodes.length ? "fail" : warnNodes.length ? "warn" : "pass",
                    domNodes: [...failNodes, ...warnNodes].slice(0, 25),
                    svgCount: svgs.length,
                    issues
                };
            }
        },
        {
            name: "zeroBrokenMediaOrFonts",
            description: "Ensure all visible <img> elements decoded with naturalWidth > 0 and zero document.fonts entries failed.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const img of document.querySelectorAll("img")) {
                    if (!H.isHiddenByCSS(img) && img.complete && img.naturalWidth === 0) {
                        domNodes.push(img);
                        issues.push("Failed image: " + (img.currentSrc || img.src));
                    }
                }
                const failedFonts: string[] = [];
                if (document.fonts) {
                    document.fonts.forEach((f) => {
                        if (f.status === "error") failedFonts.push(f.family);
                    });
                }
                if (failedFonts.length) issues.push("Failed fonts: " + failedFonts.join(", "));
                return { level: domNodes.length || failedFonts.length ? "fail" : "pass", domNodes, failedFonts, issues };
            }
        },
        {
            name: "cssAntiPatternsAemiCSSLinter",
            description: "AemiCSSLinter parity: flag @import waterfalls, transition: all, extreme z-index (> 9999), and excessive !important usage.",
            supports: 1,
            test: async () => {
                const allCSS = await WebInspectorAudit.H.allCssText();
                const issues: string[] = [];
                if (/@import\s+(?:url\(|["'])/i.test(allCSS)) {
                    issues.push("CSS uses @import (creates serial render-blocking waterfall)");
                }
                if (/transition(?:-property)?\s*:\s*all\b/i.test(allCSS)) {
                    issues.push("CSS uses transition: all (animates layout properties; specify explicit properties)");
                }
                const extremeZ = (allCSS.match(/z-index\s*:\s*(\d+)/gi) || []).filter(
                    (z) => parseInt(z.replace(/[^\d]/g, ""), 10) > 9999
                );
                if (extremeZ.length) issues.push("Extreme z-index values (> 9999): " + extremeZ.slice(0, 5).join(", "));
                const importantCount = (allCSS.match(/!\s*important\b/gi) || []).length;
                if (importantCount > 12) {
                    issues.push("High !important count (" + importantCount + "); consider cascade @layer instead");
                }
                return { level: issues.length ? "warn" : "pass", importantCount, issues };
            }
        },
        {
            name: "printStylesheetReadiness",
            description: "Check whether stylesheets declare @media print rules for clean document printing (Esperluette print harness).",
            supports: 1,
            test: async () => {
                const allCSS = await WebInspectorAudit.H.allCssText();
                const hasPrintStyles =
                    /@media[^{]*\bprint\b/i.test(allCSS) || Boolean(document.querySelector("link[rel='stylesheet'][media='print']"));
                return { level: hasPrintStyles ? "pass" : "warn", hasPrintStyles };
            }
        },
        {
            name: "forcedColorsAndContrastReadiness",
            description: "Check CSS support for forced-colors / prefers-contrast or semantic currentColor inheritance (WCAG 1.4.11).",
            supports: 1,
            test: async () => {
                const allCSS = await WebInspectorAudit.H.allCssText();
                const hasForcedColors = /forced-colors/i.test(allCSS);
                const hasPrefersContrast = /prefers-contrast/i.test(allCSS);
                const usesCurrentColor = /currentcolor/i.test(allCSS);
                return {
                    level: hasForcedColors || hasPrefersContrast || usesCurrentColor ? "pass" : "warn",
                    hasForcedColors,
                    hasPrefersContrast,
                    usesCurrentColor
                };
            }
        },
        {
            name: "asyncImageDecoding",
            description: "Verify raster <img> elements declare decoding='async' so image decoding does not block the main thread (Esperluette standard).",
            supports: 1,
            test: () => {
                const missing = Array.from(document.querySelectorAll("img")).filter((img) => {
                    const src = img.currentSrc || img.getAttribute("src") || "";
                    if (!src || src.startsWith("data:") || /\.svg(\?|$)/i.test(src)) return false;
                    return (img.getAttribute("decoding") || "").toLowerCase() !== "async";
                });
                return { level: missing.length ? "warn" : "pass", domNodes: missing, domAttributes: ["decoding"] };
            }
        }
    ]
};
