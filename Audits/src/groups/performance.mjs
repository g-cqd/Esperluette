// Group 3: Performance & Core Web Vitals
// Transcribes Google Lighthouse 13 Performance & Insights, Chrome MWG, and Esperluette byte/image budgets.

export const performanceGroup = {
    name: "Performance & Core Web Vitals",
    fileName: "Performance.audit",
    description: "Measures TTFB, FCP/LCP, CLS, DOM size, transfer budgets, image sizing/aspect ratio/codecs, duplicate image loads, HTTP/2-3, immutable Cache-Control, font-display, JS/3P footprint, and Speculation Rules.",
    supports: 1,
    tests: [
        {
            name: "navigationAndTTFB",
            description: "Check navigation TTFB (<= 200ms pass, <= 800ms warn) and avoid redirect chains (Lighthouse: server-response-time, redirects, document-latency-insight).",
            supports: 1,
            test: function () {
                var nav = performance.getEntriesByType("navigation")[0];
                if (!nav) return { level: "unsupported", reason: "PerformanceNavigationTiming unavailable" };
                var ttfb = Math.round(nav.responseStart - nav.requestStart);
                var redirects = nav.redirectCount || 0;
                var level = "pass";
                if (ttfb > 800 || redirects > 1) level = "fail";
                else if (ttfb > 200 || redirects > 0) level = "warn";
                return {
                    level: level,
                    ttfbMs: ttfb,
                    domContentLoadedMs: Math.round(nav.domContentLoadedEventEnd),
                    loadMs: Math.round(nav.loadEventEnd),
                    redirectCount: redirects,
                    protocol: nav.nextHopProtocol || "unknown"
                };
            }
        },
        {
            name: "paintTimingFCPAndLCP",
            description: "Inspect First Contentful Paint (<= 1800ms), Largest Contentful Paint (<= 2500ms), and verify above-the-fold images are not lazy-loaded (Lighthouse: first-contentful-paint, largest-contentful-paint, lcp-discovery-insight).",
            supports: 1,
            test: function () {
                var paints = performance.getEntriesByType("paint");
                var fcp = null;
                for (var i = 0; i < paints.length; i++) {
                    if (paints[i].name === "first-contentful-paint") fcp = Math.round(paints[i].startTime);
                }
                var lcpEntries = performance.getEntriesByType("largest-contentful-paint");
                var lcp = lcpEntries.length ? Math.round(lcpEntries[lcpEntries.length - 1].startTime) : null;
                var lazyAboveFold = [];
                var imgs = document.querySelectorAll("img[loading=\"lazy\"]");
                for (var j = 0; j < imgs.length; j++) {
                    var r = imgs[j].getBoundingClientRect();
                    if (r.width > 0 && r.height > 0 && r.top < window.innerHeight && r.bottom > 0) {
                        lazyAboveFold.push(imgs[j]);
                    }
                }
                var level = "pass";
                if ((fcp !== null && fcp > 3000) || (lcp !== null && lcp > 4000) || lazyAboveFold.length) level = "fail";
                else if ((fcp !== null && fcp > 1800) || (lcp !== null && lcp > 2500)) level = "warn";
                return {
                    level: level,
                    domNodes: lazyAboveFold,
                    domAttributes: ["loading", "fetchpriority"],
                    fcpMs: fcp,
                    lcpMs: lcp
                };
            }
        },
        {
            name: "cumulativeLayoutShift",
            description: "Verify Cumulative Layout Shift (CLS <= 0.1 pass, <= 0.25 warn) from buffered layout-shift entries (Lighthouse: cumulative-layout-shift, cls-culprits-insight).",
            supports: 1,
            test: function () {
                var shifts = performance.getEntriesByType("layout-shift");
                var cls = 0;
                for (var i = 0; i < shifts.length; i++) {
                    if (!shifts[i].hadRecentInput) cls += shifts[i].value || 0;
                }
                var rounded = Math.round(cls * 10000) / 10000;
                return {
                    level: rounded > 0.25 ? "fail" : (rounded > 0.1 ? "warn" : "pass"),
                    cls: rounded,
                    shiftEntries: shifts.length
                };
            }
        },
        {
            name: "domSizeBudget",
            description: "Verify DOM element count (<= 800 pass, <= 1500 warn), max depth (<= 32), and max children per parent (<= 60) (Lighthouse: dom-size-insight).",
            supports: 1,
            test: function () {
                var all = document.getElementsByTagName("*");
                var total = all.length;
                var maxDepth = 0;
                var maxChildren = 0;
                var deepest = null;
                var widest = null;
                function walk(node, depth) {
                    if (depth > maxDepth) { maxDepth = depth; deepest = node; }
                    var kids = node.children;
                    if (kids.length > maxChildren) { maxChildren = kids.length; widest = node; }
                    for (var i = 0; i < kids.length; i++) walk(kids[i], depth + 1);
                }
                if (document.documentElement) walk(document.documentElement, 1);
                var level = "pass";
                if (total > 1500 || maxDepth > 40 || maxChildren > 120) level = "fail";
                else if (total > 800 || maxDepth > 32 || maxChildren > 60) level = "warn";
                var domNodes = [];
                if (level !== "pass") {
                    if (deepest) domNodes.push(deepest);
                    if (widest && widest !== deepest) domNodes.push(widest);
                }
                return {
                    level: level,
                    domNodes: domNodes,
                    totalElements: total,
                    maxDepth: maxDepth,
                    maxChildren: maxChildren
                };
            }
        },
        {
            name: "htmlAndTotalTransferByteWeight",
            description: "Check HTML document size against Esperluette's 100 KiB budget and total transfer weight (<= 500 KiB pass, <= 1.6 MiB warn) (Esperluette: budget.htmlBytes, Lighthouse: total-byte-weight).",
            supports: 1,
            test: function () {
                var nav = performance.getEntriesByType("navigation")[0];
                var htmlBytes = (nav && nav.decodedBodySize) || document.documentElement.outerHTML.length;
                var htmlTransfer = (nav && nav.transferSize) || 0;
                var resources = performance.getEntriesByType("resource");
                var totalTransfer = htmlTransfer;
                for (var i = 0; i < resources.length; i++) {
                    totalTransfer += resources[i].transferSize || 0;
                }
                var level = "pass";
                if (htmlBytes > 100 * 1024 || totalTransfer > 1600 * 1024) level = "fail";
                else if (htmlTransfer > 50 * 1024 || totalTransfer > 500 * 1024) level = "warn";
                return {
                    level: level,
                    htmlDecodedBytes: htmlBytes,
                    htmlTransferBytes: htmlTransfer,
                    totalTransferBytes: totalTransfer,
                    requestCount: resources.length + 1
                };
            }
        },
        {
            name: "imageDimensionsAndAspectRatio",
            description: "Ensure every <img> has explicit width & height attributes, loaded cleanly, matches natural aspect ratio, and is not massively oversized (Esperluette: mwg.imgDimensions, Lighthouse: unsized-images, image-aspect-ratio, image-size-responsive).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var imgs = document.querySelectorAll("img");
                var failNodes = [];
                var warnNodes = [];
                var issues = [];
                var dpr = window.devicePixelRatio || 1;
                for (var i = 0; i < imgs.length; i++) {
                    var img = imgs[i];
                    if (H.isHiddenByCSS(img)) continue;
                    var hasW = img.hasAttribute("width");
                    var hasH = img.hasAttribute("height");
                    if (!hasW || !hasH) {
                        failNodes.push(img);
                        issues.push("<img> missing explicit width/height: " + (img.currentSrc || img.src));
                    }
                    if (img.complete && img.naturalWidth === 0) {
                        failNodes.push(img);
                        issues.push("Broken image (naturalWidth=0): " + (img.currentSrc || img.src));
                        continue;
                    }
                    var r = img.getBoundingClientRect();
                    if (img.naturalWidth > 0 && img.naturalHeight > 0 && r.width > 1 && r.height > 1) {
                        var natAR = img.naturalWidth / img.naturalHeight;
                        var dispAR = r.width / r.height;
                        var arDiff = Math.abs(natAR - dispAR) / Math.max(natAR, dispAR);
                        var objFit = getComputedStyle(img).objectFit;
                        if (arDiff > 0.12 && objFit !== "cover" && objFit !== "contain") {
                            warnNodes.push(img);
                            issues.push("Aspect ratio mismatch (" + natAR.toFixed(2) + " natural vs " + dispAR.toFixed(2) + " displayed)");
                        }
                        var expectedW = r.width * dpr;
                        if (img.naturalWidth > expectedW * 4 && img.naturalWidth > 512) {
                            warnNodes.push(img);
                            issues.push("Oversized image (" + img.naturalWidth + "px natural for " + Math.round(expectedW) + "px DPR-adjusted)");
                        }
                    }
                }
                return {
                    level: failNodes.length ? "fail" : (warnNodes.length ? "warn" : "pass"),
                    domNodes: failNodes.concat(warnNodes),
                    domAttributes: ["width", "height", "src", "srcset", "sizes"],
                    issues: issues
                };
            }
        },
        {
            name: "modernImageCodecsAndNoDuplicateLoads",
            description: "Verify raster images offer modern codecs (JXL/AVIF/WebP), serve valid MIME types (catching application/octet-stream on .jxl), and avoid duplicate network image fetches (Lighthouse: image-delivery-insight + gcqd.fr harness).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var imgs = Array.from(document.querySelectorAll("img"));
                var warnNodes = [];
                var failNodes = [];
                var issues = [];
                var entries = performance.getEntriesByType("resource");
                var imgCounts = {};
                for (var r = 0; r < entries.length; r++) {
                    var e = entries[r];
                    if (e.initiatorType === "img" || e.initiatorType === "css") {
                        if (e.name.indexOf("data:") === 0) continue;
                        imgCounts[e.name] = (imgCounts[e.name] || 0) + 1;
                    }
                }
                for (var i = 0; i < imgs.length; i++) {
                    var img = imgs[i];
                    var src = img.currentSrc || img.getAttribute("src") || "";
                    if (!src || src.indexOf("data:") === 0 || /\.svg(\?|$)/i.test(src)) continue;
                    var pic = img.closest("picture");
                    var hasModern = /\.(jxl|avif|webp)(\?|$)/i.test(src) ||
                        (pic && !!pic.querySelector("source[type=\"image/jxl\"],source[type=\"image/avif\"],source[type=\"image/webp\"]"));
                    if (!hasModern) {
                        warnNodes.push(img);
                        issues.push("Raster image lacks modern codec (JXL/AVIF/WebP): " + src);
                    }
                    try {
                        var u = new URL(src, location.href);
                        if (u.origin === location.origin) {
                            var head = await H.fetchCached(u.href, { method: "HEAD" });
                            var ct = (head.headers["content-type"] || "").toLowerCase();
                            if (head.ok && ct && ct.indexOf("image/") !== 0) {
                                failNodes.push(img);
                                issues.push("Wrong MIME type \"" + ct + "\" for image " + u.pathname + " (expected image/*)");
                            }
                        }
                    } catch (e) {}
                }
                var duplicates = [];
                var keys = Object.keys(imgCounts);
                for (var k = 0; k < keys.length; k++) {
                    if (imgCounts[keys[k]] > 1) {
                        duplicates.push(keys[k] + " (x" + imgCounts[keys[k]] + ")");
                        issues.push("Image fetched " + imgCounts[keys[k]] + " times: " + keys[k]);
                    }
                }
                return {
                    level: failNodes.length ? "fail" : ((warnNodes.length || duplicates.length) ? "warn" : "pass"),
                    domNodes: failNodes.concat(warnNodes),
                    duplicateImageRequests: duplicates,
                    issues: issues
                };
            }
        },
        {
            name: "renderBlockingResources",
            description: "Identify render-blocking stylesheets and synchronous scripts in <head> (Lighthouse: render-blocking-insight).",
            supports: 1,
            test: function () {
                var blocking = [];
                var styles = document.querySelectorAll("head link[rel=\"stylesheet\"]");
                for (var i = 0; i < styles.length; i++) {
                    var media = (styles[i].getAttribute("media") || "").trim().toLowerCase();
                    if (!media || media === "all" || media === "screen") blocking.push(styles[i]);
                }
                var scripts = document.querySelectorAll("head script[src]:not([async]):not([defer]):not([type=\"module\"])");
                for (var j = 0; j < scripts.length; j++) blocking.push(scripts[j]);
                return {
                    level: scripts.length ? "fail" : (blocking.length > 1 ? "warn" : "pass"),
                    domNodes: blocking,
                    domAttributes: ["href", "src", "rel", "async", "defer"],
                    blockingStylesheets: styles.length,
                    blockingScripts: scripts.length
                };
            }
        },
        {
            name: "modernHttpProtocol",
            description: "Ensure same-origin resources are delivered over HTTP/2 or HTTP/3 (Lighthouse: modern-http-insight).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost development server exempted from HTTP/2+ check" };
                var entries = performance.getEntriesByType("navigation").concat(performance.getEntriesByType("resource"));
                var legacy = [];
                for (var i = 0; i < entries.length; i++) {
                    var proto = (entries[i].nextHopProtocol || "").toLowerCase();
                    if (!proto) continue;
                    if (proto.indexOf("http/1") === 0) legacy.push(entries[i].name + " (" + proto + ")");
                }
                return {
                    level: legacy.length ? "warn" : "pass",
                    http1Resources: legacy.slice(0, 15)
                };
            }
        },
        {
            name: "cacheControlOnStaticAssets",
            description: "Verify /assets/* subresources send long-lived immutable Cache-Control without conflicting duplicate max-age=0 directives (Lighthouse: cache-insight + Cloudflare _headers check).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted from edge Cache-Control policy" };
                var urls = new Set();
                var res = performance.getEntriesByType("resource");
                for (var i = 0; i < res.length; i++) {
                    try {
                        var u = new URL(res[i].name);
                        if (u.origin === location.origin && u.pathname.indexOf("/assets/") === 0) urls.add(u.href);
                    } catch (e) {}
                }
                if (urls.size === 0) return { level: "pass", checkedAssets: 0 };
                var issues = [];
                var checked = [];
                var list = Array.from(urls).slice(0, 12);
                for (var j = 0; j < list.length; j++) {
                    var r = await H.fetchCached(list[j], { method: "HEAD" });
                    var cc = (r.headers["cache-control"] || "").toLowerCase();
                    checked.push({ url: list[j], cacheControl: cc || null });
                    if (!cc) {
                        issues.push(list[j] + " missing Cache-Control header");
                    } else if (/max-age\s*=\s*0|no-cache|no-store/.test(cc)) {
                        issues.push(list[j] + " has conflicting/zero Cache-Control: " + cc);
                    } else {
                        var m = cc.match(/max-age\s*=\s*(\d+)/);
                        if (!m || parseInt(m[1], 10) < 86400) {
                            issues.push(list[j] + " short Cache-Control TTL: " + cc);
                        }
                    }
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    checked: checked,
                    issues: issues
                };
            }
        },
        {
            name: "fontDisplayStrategy",
            description: "Ensure all @font-face declarations specify font-display: swap or optional to prevent invisible text (FOIT) (Lighthouse: font-display-insight).",
            supports: 1,
            test: function () {
                var missing = [];
                var totalFaces = 0;
                for (var i = 0; i < document.styleSheets.length; i++) {
                    var rules;
                    try { rules = document.styleSheets[i].cssRules; } catch (e) { continue; }
                    if (!rules) continue;
                    for (var j = 0; j < rules.length; j++) {
                        if (rules[j].type === 5) {
                            totalFaces++;
                            var fd = (rules[j].style.getPropertyValue("font-display") || "").trim().toLowerCase();
                            if (fd !== "swap" && fd !== "optional" && fd !== "fallback") {
                                missing.push(rules[j].style.getPropertyValue("font-family") + " (font-display: " + (fd || "auto") + ")");
                            }
                        }
                    }
                }
                return {
                    level: missing.length ? "warn" : "pass",
                    fontFaceCount: totalFaces,
                    issues: missing
                };
            }
        },
        {
            name: "javascriptAndThirdPartyFootprint",
            description: "Audit JavaScript script count, inline/external bytes, and third-party requests (Lighthouse: bootup-time, third-parties-insight, Esperluette zero-JS-by-default).",
            supports: 1,
            test: function () {
                var scripts = Array.from(document.querySelectorAll("script"));
                var execScripts = scripts.filter(function (s) {
                    var t = (s.getAttribute("type") || "").trim().toLowerCase();
                    return !t || t === "text/javascript" || t === "application/javascript" || t === "module";
                });
                var inlineBytes = 0;
                for (var i = 0; i < execScripts.length; i++) {
                    if (!execScripts[i].src) inlineBytes += (execScripts[i].textContent || "").length;
                }
                var res = performance.getEntriesByType("resource");
                var thirdParties = [];
                var jsTransfer = 0;
                for (var j = 0; j < res.length; j++) {
                    if (res[j].initiatorType === "script") jsTransfer += res[j].transferSize || 0;
                    try {
                        var u = new URL(res[j].name);
                        if (u.origin !== location.origin) thirdParties.push(u.hostname);
                    } catch (e) {}
                }
                var unique3P = Array.from(new Set(thirdParties));
                var level = (jsTransfer > 150 * 1024 || unique3P.length > 5) ? "warn" : "pass";
                return {
                    level: level,
                    executableScripts: execScripts.length,
                    inlineScriptBytes: inlineBytes,
                    externalScriptTransferBytes: jsTransfer,
                    thirdPartyHosts: unique3P
                };
            }
        },
        {
            name: "longTasksOnMainThread",
            description: "Inspect buffered main-thread long tasks (> 50ms) that degrade interactivity (Lighthouse: long-tasks, total-blocking-time).",
            supports: 1,
            test: function () {
                var tasks = performance.getEntriesByType("longtask");
                var totalBlocking = 0;
                for (var i = 0; i < tasks.length; i++) {
                    if (tasks[i].duration > 50) totalBlocking += (tasks[i].duration - 50);
                }
                return {
                    level: totalBlocking > 600 ? "fail" : (totalBlocking > 200 ? "warn" : "pass"),
                    longTaskCount: tasks.length,
                    estimatedTbtMs: Math.round(totalBlocking)
                };
            }
        },
        {
            name: "speculationRulesAndPreloadValidity",
            description: "Validate <script type=\"speculationrules\"> JSON syntax and check <link rel=\"preload\"> as attributes (Chrome MWG: improve-next-page-load-performance).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var specs = document.querySelectorAll("script[type=\"speculationrules\"]");
                for (var i = 0; i < specs.length; i++) {
                    try {
                        var parsed = JSON.parse(specs[i].textContent || "");
                        if (!parsed.prefetch && !parsed.prerender) {
                            domNodes.push(specs[i]);
                            issues.push("speculationrules JSON has neither prefetch nor prerender");
                        }
                    } catch (e) {
                        domNodes.push(specs[i]);
                        issues.push("Invalid speculationrules JSON: " + String(e.message || e));
                    }
                }
                var preloads = document.querySelectorAll("link[rel=\"preload\"]");
                for (var j = 0; j < preloads.length; j++) {
                    if (!(preloads[j].getAttribute("as") || "").trim()) {
                        domNodes.push(preloads[j]);
                        issues.push("<link rel=\"preload\"> missing 'as' attribute");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    speculationRulesCount: specs.length,
                    preloadCount: preloads.length,
                    issues: issues
                };
            }
        },
        {
            name: "mobileViewportTapOptimization",
            description: "Verify <meta name=\"viewport\"> includes width=device-width to avoid 300ms mobile tap delay (Lighthouse: viewport-insight).",
            supports: 1,
            test: function () {
                var meta = document.querySelector("meta[name=\"viewport\"]");
                var content = (meta && meta.getAttribute("content") || "").toLowerCase();
                var ok = !!(meta && content.indexOf("width=device-width") !== -1);
                return {
                    level: ok ? "pass" : "fail",
                    domNodes: meta ? [meta] : [],
                    domAttributes: ["content"]
                };
            }
        }
    ]
};
