// Shared audit helpers installed onto WebInspectorAudit.H via the root test-group "setup".
// IMPORTANT: Avoid template literals (backticks) because WebKit InspectorAuditAgent.cpp
// wraps audit source inside eval(`(...)`) with naive backtick escaping.
export const setupFunction = function () {
    var root = typeof WebInspectorAudit !== "undefined" && WebInspectorAudit ? WebInspectorAudit : globalThis;
    if (root.H && root.H._v === 1) return;

    var fetchCache = new Map();
    var pageRespPromise = null;
    var cssSourcesPromise = null;

    var IMPLICIT_ROLES = {
        A: function (el) { return el.hasAttribute("href") ? "link" : null; },
        AREA: function (el) { return el.hasAttribute("href") ? "link" : null; },
        ARTICLE: function () { return "article"; },
        ASIDE: function () { return "complementary"; },
        BUTTON: function () { return "button"; },
        DATALIST: function () { return "listbox"; },
        DETAILS: function () { return "group"; },
        DIALOG: function () { return "dialog"; },
        FIELDSET: function () { return "group"; },
        FIGURE: function () { return "figure"; },
        FOOTER: function (el) { return el.closest("article,aside,main,nav,section") ? null : "contentinfo"; },
        FORM: function (el) { return (el.hasAttribute("aria-label") || el.hasAttribute("aria-labelledby") || el.hasAttribute("name")) ? "form" : null; },
        H1: function () { return "heading"; },
        H2: function () { return "heading"; },
        H3: function () { return "heading"; },
        H4: function () { return "heading"; },
        H5: function () { return "heading"; },
        H6: function () { return "heading"; },
        HEADER: function (el) { return el.closest("article,aside,main,nav,section") ? null : "banner"; },
        HR: function () { return "separator"; },
        IMG: function (el) { return el.getAttribute("alt") === "" ? "presentation" : "img"; },
        INPUT: function (el) {
            var t = (el.getAttribute("type") || "text").toLowerCase();
            if (t === "button" || t === "image" || t === "reset" || t === "submit") return "button";
            if (t === "checkbox") return "checkbox";
            if (t === "radio") return "radio";
            if (t === "range") return "slider";
            if (t === "number") return "spinbutton";
            if (t === "search") return el.hasAttribute("list") ? "combobox" : "searchbox";
            if (t === "hidden") return null;
            return el.hasAttribute("list") ? "combobox" : "textbox";
        },
        LI: function (el) { return el.parentElement && (el.parentElement.tagName === "UL" || el.parentElement.tagName === "OL" || el.parentElement.tagName === "MENU") ? "listitem" : null; },
        MAIN: function () { return "main"; },
        MATH: function () { return "math"; },
        MENU: function () { return "list"; },
        METER: function () { return "meter"; },
        NAV: function () { return "navigation"; },
        OL: function () { return "list"; },
        OPTGROUP: function () { return "group"; },
        OPTION: function () { return "option"; },
        OUTPUT: function () { return "status"; },
        PROGRESS: function () { return "progressbar"; },
        SEARCH: function () { return "search"; },
        SECTION: function (el) { return (el.hasAttribute("aria-label") || el.hasAttribute("aria-labelledby")) ? "region" : null; },
        SELECT: function (el) { return (el.hasAttribute("multiple") || Number(el.getAttribute("size") || 0) > 1) ? "listbox" : "combobox"; },
        TABLE: function () { return "table"; },
        TBODY: function () { return "rowgroup"; },
        TD: function () { return "cell"; },
        TEXTAREA: function () { return "textbox"; },
        TFOOT: function () { return "rowgroup"; },
        TH: function (el) { return (el.getAttribute("scope") || "").toLowerCase() === "row" ? "rowheader" : "columnheader"; },
        THEAD: function () { return "rowgroup"; },
        TR: function () { return "row"; },
        UL: function () { return "list"; }
    };

    function hasNativeAX() {
        return typeof WebInspectorAudit !== "undefined" &&
            WebInspectorAudit &&
            WebInspectorAudit.Accessibility &&
            typeof WebInspectorAudit.Accessibility.getComputedProperties === "function";
    }

    function isHiddenByCSS(el) {
        if (!el || el.nodeType !== 1) return true;
        var cur = el;
        while (cur && cur.nodeType === 1) {
            if (cur.hasAttribute("hidden") || cur.hasAttribute("inert")) return true;
            var cs = getComputedStyle(cur);
            if (cs.display === "none" || cs.visibility === "hidden" || cs.visibility === "collapse") return true;
            cur = cur.parentElement;
        }
        return false;
    }

    function isHiddenFromAT(el) {
        if (!el || el.nodeType !== 1) return true;
        if (isHiddenByCSS(el)) return true;
        var cur = el;
        while (cur && cur.nodeType === 1) {
            if (cur.getAttribute("aria-hidden") === "true") return true;
            cur = cur.parentElement;
        }
        return false;
    }

    function isVisuallyRendered(el) {
        if (isHiddenByCSS(el)) return false;
        var rect = el.getBoundingClientRect();
        if (rect.width === 0 && rect.height === 0) return false;
        return true;
    }

    function isSrOnly(el) {
        if (isHiddenByCSS(el)) return false;
        var rect = el.getBoundingClientRect();
        var cs = getComputedStyle(el);
        return (rect.width <= 1 && rect.height <= 1) ||
            (cs.clip === "rect(0px, 0px, 0px, 0px)") ||
            (cs.clipPath && cs.clipPath.indexOf("inset(50%)") !== -1);
    }

    function computeRole(el) {
        if (!el || el.nodeType !== 1) return null;
        if (hasNativeAX()) {
            try {
                var props = WebInspectorAudit.Accessibility.getComputedProperties(el);
                if (props && props.role) return props.role;
            } catch (e) {}
        }
        var explicit = (el.getAttribute("role") || "").trim().toLowerCase();
        if (explicit) return explicit.split(/\s+/)[0];
        var fn = IMPLICIT_ROLES[el.tagName];
        return fn ? fn(el) : null;
    }

    function getElementsByRole(role) {
        if (hasNativeAX() && typeof WebInspectorAudit.Accessibility.getElementsByComputedRole === "function") {
            try {
                return Array.from(WebInspectorAudit.Accessibility.getElementsByComputedRole(role));
            } catch (e) {}
        }
        var out = [];
        var all = document.querySelectorAll("*");
        for (var i = 0; i < all.length; i++) {
            var el = all[i];
            if (isHiddenFromAT(el)) continue;
            if (computeRole(el) === role) out.push(el);
        }
        return out;
    }

    function visibleText(node) {
        if (!node) return "";
        if (node.nodeType === 3) return node.nodeValue || "";
        if (node.nodeType !== 1) return "";
        if (node.getAttribute("aria-hidden") === "true") return "";
        if (isHiddenByCSS(node)) return "";
        var tag = node.tagName;
        if (tag === "SCRIPT" || tag === "STYLE" || tag === "NOSCRIPT" || tag === "TEMPLATE") return "";
        if (tag === "SVG" || node.namespaceURI === "http://www.w3.org/2000/svg") return "";
        if (tag === "IMG") return node.getAttribute("alt") || "";
        var out = [];
        for (var c = node.firstChild; c; c = c.nextSibling) {
            var t = visibleText(c);
            if (t) out.push(t);
        }
        return out.join(" ").replace(/\s+/g, " ").trim();
    }

    function accessibleName(el) {
        if (!el || el.nodeType !== 1) return "";
        if (hasNativeAX()) {
            try {
                var props = WebInspectorAudit.Accessibility.getComputedProperties(el);
                if (props && typeof props.label === "string" && props.label.trim()) return props.label.trim();
            } catch (e) {}
        }
        var labelledBy = (el.getAttribute("aria-labelledby") || "").trim();
        if (labelledBy) {
            var parts = [];
            var ids = labelledBy.split(/\s+/);
            for (var i = 0; i < ids.length; i++) {
                var ref = document.getElementById(ids[i]);
                if (ref) parts.push((ref.textContent || "").trim());
            }
            var joined = parts.join(" ").replace(/\s+/g, " ").trim();
            if (joined) return joined;
        }
        var ariaLabel = (el.getAttribute("aria-label") || "").trim();
        if (ariaLabel) return ariaLabel;
        if (el.tagName === "INPUT" || el.tagName === "SELECT" || el.tagName === "TEXTAREA") {
            if (el.id) {
                var labels = document.querySelectorAll("label[for]");
                for (var j = 0; j < labels.length; j++) {
                    if (labels[j].getAttribute("for") === el.id && !isHiddenByCSS(labels[j])) {
                        var lt = (labels[j].textContent || "").replace(/\s+/g, " ").trim();
                        if (lt) return lt;
                    }
                }
            }
            var parentLabel = el.closest("label");
            if (parentLabel && !isHiddenByCSS(parentLabel)) {
                var plt = (parentLabel.textContent || "").replace(/\s+/g, " ").trim();
                if (plt) return plt;
            }
            if (el.tagName === "INPUT") {
                var itype = (el.getAttribute("type") || "").toLowerCase();
                if (itype === "image") return (el.getAttribute("alt") || "").trim();
                if (itype === "submit" || itype === "reset" || itype === "button") {
                    return (el.getAttribute("value") || "").trim();
                }
            }
        }
        if (el.tagName === "IMG" || el.tagName === "AREA") {
            var alt = el.getAttribute("alt");
            if (alt !== null) return alt.trim();
        }
        var vt = visibleText(el);
        if (vt) return vt;
        return (el.getAttribute("title") || "").trim();
    }

    function getAXProps(el) {
        if (hasNativeAX()) {
            try {
                var props = WebInspectorAudit.Accessibility.getComputedProperties(el);
                if (props) return props;
            } catch (e) {}
        }
        return {
            role: computeRole(el),
            label: accessibleName(el),
            hidden: isHiddenFromAT(el)
        };
    }

    function normalizeAlphaNum(str) {
        return String(str || "")
            .toLowerCase()
            .replace(/[^\p{L}\p{N}]+/gu, " ")
            .trim();
    }

    // Color parsing & WCAG 2.1 contrast calculation
    var colorCanvas = null;
    var colorCtx = null;
    function parseColor(str) {
        if (!str || str === "transparent") return [0, 0, 0, 0];
        var m = str.match(/^rgba?\(\s*([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:[\s,/]+([\d.]+%?))?\s*\)$/i);
        if (m) {
            var a = m[4] === undefined ? 1 : (m[4].indexOf("%") !== -1 ? parseFloat(m[4]) / 100 : parseFloat(m[4]));
            return [parseFloat(m[1]), parseFloat(m[2]), parseFloat(m[3]), isNaN(a) ? 1 : a];
        }
        // Use 1x1 canvas to resolve modern CSS color functions (oklab, color-mix, light-dark, display-p3)
        try {
            if (!colorCanvas) {
                colorCanvas = document.createElement("canvas");
                colorCanvas.width = 1;
                colorCanvas.height = 1;
                colorCtx = colorCanvas.getContext("2d", { willReadFrequently: true });
            }
            colorCtx.clearRect(0, 0, 1, 1);
            colorCtx.fillStyle = "rgba(0,0,0,0)";
            colorCtx.fillStyle = str;
            colorCtx.fillRect(0, 0, 1, 1);
            var d = colorCtx.getImageData(0, 0, 1, 1).data;
            return [d[0], d[1], d[2], d[3] / 255];
        } catch (e) {
            return null;
        }
    }

    function compositeOver(fg, bg) {
        var a = fg[3];
        if (a >= 0.999) return [fg[0], fg[1], fg[2], 1];
        var outA = a + bg[3] * (1 - a);
        if (outA <= 0) return [0, 0, 0, 0];
        return [
            (fg[0] * a + bg[0] * bg[3] * (1 - a)) / outA,
            (fg[1] * a + bg[1] * bg[3] * (1 - a)) / outA,
            (fg[2] * a + bg[2] * bg[3] * (1 - a)) / outA,
            outA
        ];
    }

    function effectiveBackground(el) {
        var layers = [];
        var cur = el;
        while (cur && cur.nodeType === 1) {
            var cs = getComputedStyle(cur);
            if (cs.backgroundImage && cs.backgroundImage !== "none") return null;
            var c = parseColor(cs.backgroundColor);
            if (c && c[3] > 0) {
                layers.push(c);
                if (c[3] >= 0.999) break;
            }
            cur = cur.parentElement;
        }
        var dark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
        var base = dark ? [18, 18, 17, 1] : [255, 255, 255, 1];
        for (var i = layers.length - 1; i >= 0; i--) {
            base = compositeOver(layers[i], base);
        }
        return base;
    }

    function luminance(rgb) {
        var c = [rgb[0] / 255, rgb[1] / 255, rgb[2] / 255].map(function (v) {
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        });
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
    }

    function contrastRatio(fg, bg) {
        var effFg = compositeOver(fg, bg);
        var l1 = luminance(effFg);
        var l2 = luminance(bg);
        var hi = Math.max(l1, l2);
        var lo = Math.min(l1, l2);
        return (hi + 0.05) / (lo + 0.05);
    }

    function isBCP47(tag) {
        if (!tag) return false;
        return /^[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*$/.test(tag.trim());
    }

    function isLocalhost() {
        var h = location.hostname;
        return h === "localhost" || h === "127.0.0.1" || h === "::1" || h.endsWith(".local");
    }

    function fetchCached(url, opts) {
        var method = (opts && opts.method) || "GET";
        var accept = (opts && opts.headers && opts.headers.Accept) || "";
        var key = method + "|" + accept + "|" + url;
        if (fetchCache.has(key)) return fetchCache.get(key);
        var p = (async function () {
            var ctrl = typeof AbortController !== "undefined" ? new AbortController() : null;
            var timer = ctrl ? setTimeout(function () { ctrl.abort(); }, 5000) : null;
            try {
                var fetchOpts = {
                    method: method,
                    cache: "no-store",
                    credentials: "same-origin",
                    headers: (opts && opts.headers) || {}
                };
                if (ctrl) fetchOpts.signal = ctrl.signal;
                var res = await fetch(url, fetchOpts);
                var headers = {};
                res.headers.forEach(function (v, k) { headers[k.toLowerCase()] = v; });
                var text = method === "HEAD" ? "" : await res.text();
                return { ok: res.ok, status: res.status, url: res.url, headers: headers, text: text };
            } catch (err) {
                return { ok: false, status: 0, url: url, headers: {}, text: "", error: String(err && err.message || err) };
            } finally {
                if (timer) clearTimeout(timer);
            }
        })();
        fetchCache.set(key, p);
        return p;
    }

    function pageResponse() {
        if (!pageRespPromise) {
            pageRespPromise = fetchCached(location.href, { method: "GET" });
        }
        return pageRespPromise;
    }

    function allCssSources() {
        if (!cssSourcesPromise) {
            cssSourcesPromise = (async function () {
                var out = [];
                var styles = document.querySelectorAll("style");
                for (var i = 0; i < styles.length; i++) {
                    out.push({ name: "<style>#" + (i + 1), text: styles[i].textContent || "" });
                }
                var links = document.querySelectorAll("link[rel=\"stylesheet\"][href]");
                for (var j = 0; j < links.length; j++) {
                    try {
                        var u = new URL(links[j].getAttribute("href"), location.href);
                        if (u.origin === location.origin) {
                            var r = await fetchCached(u.href, { method: "GET" });
                            if (r.ok) out.push({ name: u.pathname, text: r.text });
                        }
                    } catch (e) {}
                }
                return out;
            })();
        }
        return cssSourcesPromise;
    }

    async function sha256Base64(text) {
        if (!crypto || !crypto.subtle) return null;
        var bytes = new TextEncoder().encode(text);
        var digest = await crypto.subtle.digest("SHA-256", bytes);
        var arr = new Uint8Array(digest);
        var bin = "";
        for (var i = 0; i < arr.length; i++) bin += String.fromCharCode(arr[i]);
        return btoa(bin);
    }

    function selectorHint(el) {
        if (!el || el.nodeType !== 1) return "";
        var s = el.tagName.toLowerCase();
        if (el.id) s += "#" + el.id;
        else if (el.classList && el.classList.length) s += "." + Array.from(el.classList).slice(0, 2).join(".");
        return s;
    }

    root.H = {
        _v: 1,
        hasNativeAX: hasNativeAX,
        isHiddenByCSS: isHiddenByCSS,
        isHiddenFromAT: isHiddenFromAT,
        isVisuallyRendered: isVisuallyRendered,
        isSrOnly: isSrOnly,
        computeRole: computeRole,
        getElementsByRole: getElementsByRole,
        visibleText: visibleText,
        accessibleName: accessibleName,
        getAXProps: getAXProps,
        normalizeAlphaNum: normalizeAlphaNum,
        parseColor: parseColor,
        effectiveBackground: effectiveBackground,
        contrastRatio: contrastRatio,
        isBCP47: isBCP47,
        isLocalhost: isLocalhost,
        fetchCached: fetchCached,
        pageResponse: pageResponse,
        allCssSources: allCssSources,
        sha256Base64: sha256Base64,
        selectorHint: selectorHint
    };
};
