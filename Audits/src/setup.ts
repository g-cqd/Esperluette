import type {
    AccessibilityProps,
    AuditHelpers,
    CssSource,
    FetchSnapshot,
    RgbaColor,
    WebInspectorAuditGlobal
} from "./types.ts";

/**
 * Shared audit runtime installed onto `WebInspectorAudit.H` via Safari's root `"setup"` hook.
 * Zero page global pollution; uses native `WebInspectorAudit.Accessibility` with pure-DOM fallback.
 */
export const setupFunction = (): void => {
    const root = (
        typeof WebInspectorAudit !== "undefined" && WebInspectorAudit ? WebInspectorAudit : globalThis
    ) as unknown as WebInspectorAuditGlobal;
    if (root.H && root.H._v === 2) return;

    const fetchCache = new Map<string, Promise<FetchSnapshot>>();
    let pageRespPromise: Promise<FetchSnapshot> | null = null;
    let cssSourcesPromise: Promise<CssSource[]> | null = null;
    let colorCtx: CanvasRenderingContext2D | null = null;

    const IMPLICIT_ROLES: Readonly<Record<string, (el: Element) => string | null>> = {
        A: (el) => (el.hasAttribute("href") ? "link" : null),
        AREA: (el) => (el.hasAttribute("href") ? "link" : null),
        ARTICLE: () => "article",
        ASIDE: () => "complementary",
        BUTTON: () => "button",
        DATALIST: () => "listbox",
        DETAILS: () => "group",
        DIALOG: () => "dialog",
        FIELDSET: () => "group",
        FIGURE: () => "figure",
        FOOTER: (el) => (el.closest("article,aside,main,nav,section") ? null : "contentinfo"),
        FORM: (el) =>
            el.hasAttribute("aria-label") || el.hasAttribute("aria-labelledby") || el.hasAttribute("name")
                ? "form"
                : null,
        H1: () => "heading",
        H2: () => "heading",
        H3: () => "heading",
        H4: () => "heading",
        H5: () => "heading",
        H6: () => "heading",
        HEADER: (el) => (el.closest("article,aside,main,nav,section") ? null : "banner"),
        HR: () => "separator",
        IMG: (el) => (el.getAttribute("alt") === "" ? "presentation" : "img"),
        INPUT: (el) => {
            const t = (el.getAttribute("type") || "text").toLowerCase();
            if (t === "button" || t === "image" || t === "reset" || t === "submit") return "button";
            if (t === "checkbox" || t === "radio") return t;
            if (t === "range") return "slider";
            if (t === "number") return "spinbutton";
            if (t === "search") return el.hasAttribute("list") ? "combobox" : "searchbox";
            if (t === "hidden") return null;
            return el.hasAttribute("list") ? "combobox" : "textbox";
        },
        LI: (el) =>
            el.parentElement && ["UL", "OL", "MENU"].includes(el.parentElement.tagName) ? "listitem" : null,
        MAIN: () => "main",
        MATH: () => "math",
        MENU: () => "list",
        METER: () => "meter",
        NAV: () => "navigation",
        OL: () => "list",
        OPTGROUP: () => "group",
        OPTION: () => "option",
        OUTPUT: () => "status",
        PROGRESS: () => "progressbar",
        SEARCH: () => "search",
        SECTION: (el) =>
            el.hasAttribute("aria-label") || el.hasAttribute("aria-labelledby") ? "region" : null,
        SELECT: (el) =>
            el.hasAttribute("multiple") || Number(el.getAttribute("size") || 0) > 1 ? "listbox" : "combobox",
        TABLE: () => "table",
        TBODY: () => "rowgroup",
        TD: () => "cell",
        TEXTAREA: () => "textbox",
        TFOOT: () => "rowgroup",
        TH: (el) => ((el.getAttribute("scope") || "").toLowerCase() === "row" ? "rowheader" : "columnheader"),
        THEAD: () => "rowgroup",
        TR: () => "row",
        UL: () => "list"
    };

    const hasNativeAX = (): boolean =>
        typeof WebInspectorAudit !== "undefined" &&
        Boolean(WebInspectorAudit?.Accessibility) &&
        typeof WebInspectorAudit.Accessibility?.getComputedProperties === "function";

    const isHiddenByCSS = (el: Element | null): boolean => {
        if (!el || el.nodeType !== 1) return true;
        let cur: Element | null = el;
        while (cur && cur.nodeType === 1) {
            if (cur.hasAttribute("hidden") || cur.hasAttribute("inert")) return true;
            const cs = getComputedStyle(cur);
            if (cs.display === "none" || cs.visibility === "hidden" || cs.visibility === "collapse") return true;
            cur = cur.parentElement;
        }
        return false;
    };

    const isHiddenFromAT = (el: Element | null): boolean => {
        if (!el || el.nodeType !== 1 || isHiddenByCSS(el)) return true;
        let cur: Element | null = el;
        while (cur && cur.nodeType === 1) {
            if (cur.getAttribute("aria-hidden") === "true") return true;
            cur = cur.parentElement;
        }
        return false;
    };

    const isVisuallyRendered = (el: Element | null): boolean => {
        if (!el || isHiddenByCSS(el)) return false;
        const rect = el.getBoundingClientRect();
        return rect.width > 0 || rect.height > 0;
    };

    const isSrOnly = (el: Element | null): boolean => {
        if (!el || isHiddenByCSS(el)) return false;
        const rect = el.getBoundingClientRect();
        const cs = getComputedStyle(el);
        return (
            (rect.width <= 1 && rect.height <= 1) ||
            cs.clip === "rect(0px, 0px, 0px, 0px)" ||
            Boolean(cs.clipPath && cs.clipPath.includes("inset(50%)"))
        );
    };

    const computeRole = (el: Element | null): string | null => {
        if (!el || el.nodeType !== 1) return null;
        if (hasNativeAX()) {
            try {
                const props = WebInspectorAudit.Accessibility?.getComputedProperties(el);
                if (props?.role) return props.role;
            } catch {
                // Fall back to DOM computation
            }
        }
        const explicit = (el.getAttribute("role") || "").trim().toLowerCase();
        if (explicit) return explicit.split(/\s+/)[0] || null;
        const resolver = IMPLICIT_ROLES[el.tagName];
        return resolver ? resolver(el) : null;
    };

    const getElementsByRole = (role: string): Element[] => {
        if (hasNativeAX() && typeof WebInspectorAudit.Accessibility?.getElementsByComputedRole === "function") {
            try {
                return Array.from(WebInspectorAudit.Accessibility.getElementsByComputedRole(role));
            } catch {
                // Fall back to DOM traversal
            }
        }
        const out: Element[] = [];
        for (const el of document.querySelectorAll("*")) {
            if (!isHiddenFromAT(el) && computeRole(el) === role) out.push(el);
        }
        return out;
    };

    const visibleText = (node: Node | null): string => {
        if (!node) return "";
        if (node.nodeType === 3) return node.nodeValue || "";
        if (node.nodeType !== 1) return "";
        const el = node as Element;
        if (el.getAttribute("aria-hidden") === "true" || isHiddenByCSS(el)) return "";
        const tag = el.tagName;
        if (tag === "SCRIPT" || tag === "STYLE" || tag === "NOSCRIPT" || tag === "TEMPLATE") return "";
        if (tag === "SVG" || el.namespaceURI === "http://www.w3.org/2000/svg") return "";
        if (tag === "IMG") return el.getAttribute("alt") || "";
        const out: string[] = [];
        for (let c = el.firstChild; c; c = c.nextSibling) {
            const text = visibleText(c);
            if (text) out.push(text);
        }
        return out.join(" ").replace(/\s+/g, " ").trim();
    };

    const formControlLabel = (el: Element): string => {
        if (el.id) {
            for (const label of document.querySelectorAll("label[for]")) {
                if (label.getAttribute("for") === el.id && !isHiddenByCSS(label)) {
                    const text = (label.textContent || "").replace(/\s+/g, " ").trim();
                    if (text) return text;
                }
            }
        }
        const wrapping = el.closest("label");
        if (wrapping && !isHiddenByCSS(wrapping)) {
            const text = (wrapping.textContent || "").replace(/\s+/g, " ").trim();
            if (text) return text;
        }
        if (el.tagName === "INPUT") {
            const kind = (el.getAttribute("type") || "").toLowerCase();
            if (kind === "image") return (el.getAttribute("alt") || "").trim();
            if (kind === "submit" || kind === "reset" || kind === "button") {
                return (el.getAttribute("value") || "").trim();
            }
        }
        return "";
    };

    const accessibleName = (el: Element | null): string => {
        if (!el || el.nodeType !== 1) return "";
        if (hasNativeAX()) {
            try {
                const props = WebInspectorAudit.Accessibility?.getComputedProperties(el);
                if (props && typeof props.label === "string" && props.label.trim()) return props.label.trim();
            } catch {
                // Fall back to DOM computation
            }
        }
        const labelledBy = (el.getAttribute("aria-labelledby") || "").trim();
        if (labelledBy) {
            const joined = labelledBy
                .split(/\s+/)
                .map((id) => (document.getElementById(id)?.textContent || "").trim())
                .filter(Boolean)
                .join(" ")
                .replace(/\s+/g, " ")
                .trim();
            if (joined) return joined;
        }
        const ariaLabel = (el.getAttribute("aria-label") || "").trim();
        if (ariaLabel) return ariaLabel;
        if (el.tagName === "INPUT" || el.tagName === "SELECT" || el.tagName === "TEXTAREA") {
            const label = formControlLabel(el);
            if (label) return label;
        }
        if (el.tagName === "IMG" || el.tagName === "AREA") {
            const alt = el.getAttribute("alt");
            if (alt !== null) return alt.trim();
        }
        return visibleText(el) || (el.getAttribute("title") || "").trim();
    };

    const getAXProps = (el: Element | null): AccessibilityProps => {
        if (el && hasNativeAX()) {
            try {
                const props = WebInspectorAudit.Accessibility?.getComputedProperties(el);
                if (props) return props;
            } catch {
                // Fall back to DOM computation
            }
        }
        return { role: computeRole(el), label: accessibleName(el), hidden: isHiddenFromAT(el) };
    };

    const normalizeAlphaNum = (str: string): string =>
        String(str || "")
            .toLowerCase()
            .replace(/[^\p{L}\p{N}]+/gu, " ")
            .trim();

    const parseColor = (str: string): RgbaColor | null => {
        if (!str || str === "transparent") return [0, 0, 0, 0];
        const m = str.match(/^rgba?\(\s*([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:[\s,/]+([\d.]+%?))?\s*\)$/i);
        if (m) {
            const alpha =
                m[4] === undefined ? 1 : m[4].includes("%") ? parseFloat(m[4]) / 100 : parseFloat(m[4]);
            return [parseFloat(m[1]), parseFloat(m[2]), parseFloat(m[3]), Number.isNaN(alpha) ? 1 : alpha];
        }
        try {
            if (!colorCtx) {
                const canvas = document.createElement("canvas");
                canvas.width = 1;
                canvas.height = 1;
                colorCtx = canvas.getContext("2d", { willReadFrequently: true });
            }
            if (!colorCtx) return null;
            colorCtx.clearRect(0, 0, 1, 1);
            colorCtx.fillStyle = "rgba(0,0,0,0)";
            colorCtx.fillStyle = str;
            colorCtx.fillRect(0, 0, 1, 1);
            const d = colorCtx.getImageData(0, 0, 1, 1).data;
            return [d[0], d[1], d[2], d[3] / 255];
        } catch {
            return null;
        }
    };

    const compositeOver = (fg: RgbaColor, bg: RgbaColor): RgbaColor => {
        const a = fg[3];
        if (a >= 0.999) return [fg[0], fg[1], fg[2], 1];
        const outA = a + bg[3] * (1 - a);
        if (outA <= 0) return [0, 0, 0, 0];
        return [
            (fg[0] * a + bg[0] * bg[3] * (1 - a)) / outA,
            (fg[1] * a + bg[1] * bg[3] * (1 - a)) / outA,
            (fg[2] * a + bg[2] * bg[3] * (1 - a)) / outA,
            outA
        ];
    };

    const effectiveBackground = (el: Element | null): RgbaColor | null => {
        const layers: RgbaColor[] = [];
        let cur = el;
        while (cur && cur.nodeType === 1) {
            const cs = getComputedStyle(cur);
            if (cs.backgroundImage && cs.backgroundImage !== "none") return null;
            const c = parseColor(cs.backgroundColor);
            if (c && c[3] > 0) {
                layers.push(c);
                if (c[3] >= 0.999) break;
            }
            cur = cur.parentElement;
        }
        const dark = Boolean(window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches);
        let base: RgbaColor = dark ? [18, 18, 17, 1] : [255, 255, 255, 1];
        for (let i = layers.length - 1; i >= 0; i--) base = compositeOver(layers[i], base);
        return base;
    };

    const luminance = (rgb: RgbaColor): number => {
        const [r, g, b] = [rgb[0] / 255, rgb[1] / 255, rgb[2] / 255].map((v) =>
            v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        );
        return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };

    const contrastRatio = (fg: RgbaColor, bg: RgbaColor): number => {
        const l1 = luminance(compositeOver(fg, bg));
        const l2 = luminance(bg);
        return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
    };

    const isBCP47 = (tag: string | null | undefined): boolean =>
        Boolean(tag && /^[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*$/.test(tag.trim()));

    const isLocalhost = (): boolean => {
        const h = location.hostname;
        return h === "localhost" || h === "127.0.0.1" || h === "::1" || h.endsWith(".local");
    };

    const parseCsp = (header: string): Record<string, string[]> => {
        const directives: Record<string, string[]> = {};
        for (const part of header.split(";")) {
            const trimmed = part.trim();
            if (!trimmed) continue;
            const tokens = trimmed.split(/\s+/);
            directives[tokens[0].toLowerCase()] = tokens.slice(1);
        }
        return directives;
    };

    const executableScripts = (): HTMLScriptElement[] =>
        Array.from(document.querySelectorAll("script")).filter((s) => {
            const t = (s.getAttribute("type") || "").trim().toLowerCase();
            return !t || t === "text/javascript" || t === "application/javascript" || t === "module";
        });

    const fetchCached = (
        url: string,
        opts?: { method?: string; headers?: Record<string, string> }
    ): Promise<FetchSnapshot> => {
        const method = opts?.method || "GET";
        const accept = opts?.headers?.Accept || "";
        const key = method + "|" + accept + "|" + url;
        const cached = fetchCache.get(key);
        if (cached) return cached;
        const pending = (async (): Promise<FetchSnapshot> => {
            const ctrl = typeof AbortController !== "undefined" ? new AbortController() : null;
            const timer = ctrl ? setTimeout(() => ctrl.abort(), 5000) : null;
            try {
                const init: RequestInit = {
                    method,
                    cache: "no-store",
                    credentials: "same-origin",
                    headers: opts?.headers || {}
                };
                if (ctrl) init.signal = ctrl.signal;
                const res = await fetch(url, init);
                const headers: Record<string, string> = {};
                res.headers.forEach((v, k) => {
                    headers[k.toLowerCase()] = v;
                });
                const text = method === "HEAD" ? "" : await res.text();
                return { ok: res.ok, status: res.status, url: res.url, headers, text };
            } catch (err) {
                return {
                    ok: false,
                    status: 0,
                    url,
                    headers: {},
                    text: "",
                    error: String((err as Error)?.message || err)
                };
            } finally {
                if (timer) clearTimeout(timer);
            }
        })();
        fetchCache.set(key, pending);
        return pending;
    };

    const pageResponse = (): Promise<FetchSnapshot> => {
        if (!pageRespPromise) pageRespPromise = fetchCached(location.href, { method: "GET" });
        return pageRespPromise;
    };

    const allCssSources = (): Promise<CssSource[]> => {
        if (!cssSourcesPromise) {
            cssSourcesPromise = (async (): Promise<CssSource[]> => {
                const out: CssSource[] = [];
                let idx = 0;
                for (const style of document.querySelectorAll("style")) {
                    out.push({ name: "<style>#" + ++idx, text: style.textContent || "" });
                }
                for (const link of document.querySelectorAll("link[rel='stylesheet'][href]")) {
                    try {
                        const u = new URL(link.getAttribute("href") || "", location.href);
                        if (u.origin === location.origin) {
                            const r = await fetchCached(u.href, { method: "GET" });
                            if (r.ok) out.push({ name: u.pathname, text: r.text });
                        }
                    } catch {
                        // Ignore malformed stylesheet URL
                    }
                }
                return out;
            })();
        }
        return cssSourcesPromise;
    };

    const allCssText = async (): Promise<string> =>
        (await allCssSources()).map((s) => s.text).join(String.fromCharCode(10));

    const sha256Base64 = async (text: string): Promise<string | null> => {
        if (!crypto?.subtle) return null;
        const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
        const bytes = new Uint8Array(digest);
        let bin = "";
        for (const byte of bytes) bin += String.fromCharCode(byte);
        return btoa(bin);
    };

    const selectorHint = (el: Element | null): string => {
        if (!el || el.nodeType !== 1) return "";
        let hint = el.tagName.toLowerCase();
        if (el.id) hint += "#" + el.id;
        else if (el.classList.length) hint += "." + Array.from(el.classList).slice(0, 2).join(".");
        return hint;
    };

    const helpers: AuditHelpers = {
        _v: 2,
        hasNativeAX,
        isHiddenByCSS,
        isHiddenFromAT,
        isVisuallyRendered,
        isSrOnly,
        computeRole,
        getElementsByRole,
        visibleText,
        accessibleName,
        getAXProps,
        normalizeAlphaNum,
        parseColor,
        effectiveBackground,
        contrastRatio,
        isBCP47,
        isLocalhost,
        parseCsp,
        executableScripts,
        fetchCached,
        pageResponse,
        allCssSources,
        allCssText,
        sha256Base64,
        selectorHint
    };
    root.H = helpers;
};
