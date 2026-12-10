import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 1: HTML & W3C / WHATWG Conformance (24 checks)
 * Parity with W3C Nu HTML Checker, Esperluette WHATWGValidator, and Lighthouse HTML Best Practices.
 */
export const htmlW3CGroup: AuditGroupSpec = {
    name: "HTML & W3C / WHATWG Conformance",
    fileName: "HTMLAndW3C.audit",
    description:
        "Validates HTML5 doctype, UTF-8 charset, language tags, unique IDs, valid IDREFs, WHATWG content models, table geometry, SVG 2 attributes, and obsolete element rules.",
    supports: 1,
    tests: [
        {
            name: "doctypePresent",
            description: "Ensure the document declares a valid HTML5 <!DOCTYPE html> to avoid quirks mode (Lighthouse: doctype).",
            supports: 1,
            test: () => {
                const dt = document.doctype;
                const valid = Boolean(dt?.name?.toLowerCase() === "html" && document.compatMode === "CSS1Compat");
                return { level: valid ? "pass" : "fail", compatMode: document.compatMode, doctype: dt?.name || null };
            }
        },
        {
            name: "charsetUtf8",
            description: "Ensure <meta charset='utf-8'> is declared in <head> (Esperluette: w3c.meta-charset, Lighthouse: charset).",
            supports: 1,
            test: () => {
                const meta = document.querySelector("head meta[charset]");
                const charset = (meta?.getAttribute("charset") || document.characterSet || "").toLowerCase();
                const ok = Boolean(meta && charset === "utf-8");
                return {
                    level: ok ? "pass" : charset === "utf-8" ? "warn" : "fail",
                    domNodes: meta ? [meta] : [],
                    domAttributes: ["charset"],
                    characterSet: document.characterSet
                };
            }
        },
        {
            name: "documentTitle",
            description: "Ensure <head> contains a non-empty <title> element (Esperluette: w3c.head-title, Lighthouse: document-title).",
            supports: 1,
            test: () => {
                const titleEl = document.querySelector("head title");
                const text = (document.title || "").trim();
                return {
                    level: titleEl && text.length > 0 ? "pass" : "fail",
                    domNodes: titleEl ? [titleEl] : document.head ? [document.head] : [],
                    title: text
                };
            }
        },
        {
            name: "htmlLangValid",
            description: "Ensure <html> declares a valid BCP 47 lang matching xml:lang if present (Esperluette: w3c.html-lang, Lighthouse: html-has-lang/html-lang-valid).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const html = document.documentElement;
                const lang = (html.getAttribute("lang") || "").trim();
                const xmlLang = (html.getAttribute("xml:lang") || "").trim();
                const issues: string[] = [];
                if (!lang) issues.push("<html> missing lang attribute");
                else if (!H.isBCP47(lang)) issues.push("Invalid BCP 47 lang: " + lang);
                if (xmlLang) {
                    if (!H.isBCP47(xmlLang)) issues.push("Invalid xml:lang: " + xmlLang);
                    else if (lang && lang.split("-")[0].toLowerCase() !== xmlLang.split("-")[0].toLowerCase()) {
                        issues.push("lang (" + lang + ") and xml:lang (" + xmlLang + ") base languages differ");
                    }
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    domNodes: issues.length ? [html] : [],
                    domAttributes: ["lang", "xml:lang"],
                    lang: lang || null,
                    issues
                };
            }
        },
        {
            name: "obsoleteElements",
            description: "Ensure no obsolete HTML elements (font, center, marquee, blink, strike, etc.) exist in the DOM (Esperluette: w3c.obsolete-element).",
            supports: 1,
            test: () => {
                const selector =
                    "acronym,applet,basefont,big,blink,center,dir,font,frame,frameset,isindex,keygen,marquee,menuitem,nobr,noembed,noframes,param,plaintext,rb,rtc,strike,tt,xmp";
                const domNodes = Array.from(document.querySelectorAll(selector));
                return { level: domNodes.length ? "fail" : "pass", domNodes, count: domNodes.length };
            }
        },
        {
            name: "uniqueValidIds",
            description: "Ensure every id attribute is non-empty, contains no whitespace, and is unique (Esperluette: w3c.duplicate-id, Lighthouse: duplicate-id-aria).",
            supports: 1,
            test: () => {
                const seen = new Set<string>();
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("[id]")) {
                    const id = el.getAttribute("id") || "";
                    if (!id || /\s/.test(id)) {
                        domNodes.push(el);
                        issues.push("Invalid id: '" + id + "'");
                    } else if (seen.has(id)) {
                        domNodes.push(el);
                        issues.push("Duplicate id: '" + id + "'");
                    } else {
                        seen.add(id);
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["id"], issues };
            }
        },
        {
            name: "danglingIdRefs",
            description: "Ensure every for, aria-labelledby, aria-describedby, aria-controls, aria-owns, aria-activedescendant, and headers attribute references an existing id (Esperluette: w3c.dangling-idref).",
            supports: 1,
            test: () => {
                const attrs = [
                    "for", "aria-labelledby", "aria-describedby", "aria-controls",
                    "aria-owns", "aria-activedescendant", "headers"
                ];
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll(attrs.map((a) => "[" + a + "]").join(","))) {
                    let bad = false;
                    for (const attr of attrs) {
                        if (attr === "for" && el.tagName !== "LABEL" && el.tagName !== "OUTPUT") continue;
                        const val = el.getAttribute(attr);
                        if (!val) continue;
                        for (const id of val.trim().split(/\s+/)) {
                            if (id && !document.getElementById(id)) {
                                bad = true;
                                issues.push(attr + "='" + id + "' not found");
                            }
                        }
                    }
                    if (bad) domNodes.push(el);
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: attrs, issues };
            }
        },
        {
            name: "interactiveNesting",
            description: "Ensure interactive elements are not nested inside <a> or <button> (Esperluette: whatwg.interactive-nesting).",
            supports: 1,
            test: () => {
                const sel =
                    "a a,a button,a details,a embed,a iframe,a label,a select,a textarea,button a,button button,button details,button embed,button iframe,button label,button select,button textarea";
                const domNodes = Array.from(document.querySelectorAll(sel));
                return { level: domNodes.length ? "fail" : "pass", domNodes };
            }
        },
        {
            name: "landmarkNestingAndSingleMain",
            description: "Ensure at most one visible <main> landmark and no nested <header>/<footer> elements (Esperluette: whatwg.single-main, whatwg.landmark-nesting).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const mains = Array.from(document.querySelectorAll("main")).filter((m) => !H.isHiddenByCSS(m));
                const nested = Array.from(
                    document.querySelectorAll("header header, header footer, footer header, footer footer")
                );
                const domNodes: Element[] = [];
                const issues: string[] = [];
                if (mains.length > 1) {
                    domNodes.push(...mains);
                    issues.push("Found " + mains.length + " visible <main> elements (max 1)");
                }
                if (nested.length) {
                    domNodes.push(...nested);
                    issues.push("Found " + nested.length + " nested <header>/<footer> element(s)");
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        },
        {
            name: "listAndDefinitionListStructure",
            description: "Ensure <ul>/<ol>/<li>/<dl>/<dt>/<dd> follow WHATWG list content models (Esperluette: whatwg.list-child/dl-child, Lighthouse: list/listitem/definition-list/dlitem).",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const list of document.querySelectorAll("ul, ol")) {
                    for (const child of list.children) {
                        if (!["LI", "SCRIPT", "TEMPLATE"].includes(child.tagName)) {
                            domNodes.push(child);
                            issues.push("<" + list.tagName.toLowerCase() + "> invalid child <" + child.tagName.toLowerCase() + ">");
                        }
                    }
                }
                for (const li of document.querySelectorAll("li")) {
                    if (!li.parentElement || !["UL", "OL", "MENU"].includes(li.parentElement.tagName)) {
                        domNodes.push(li);
                        issues.push("<li> not contained in <ul>, <ol>, or <menu>");
                    }
                }
                for (const dl of document.querySelectorAll("dl")) {
                    for (const child of dl.children) {
                        if (!["DT", "DD", "DIV", "SCRIPT", "TEMPLATE"].includes(child.tagName)) {
                            domNodes.push(child);
                            issues.push("<dl> invalid child <" + child.tagName.toLowerCase() + ">");
                        }
                    }
                }
                for (const item of document.querySelectorAll("dt, dd")) {
                    const p = item.parentElement;
                    const ok = p && (p.tagName === "DL" || (p.tagName === "DIV" && p.parentElement?.tagName === "DL"));
                    if (!ok) {
                        domNodes.push(item);
                        issues.push("<" + item.tagName.toLowerCase() + "> not wrapped in <dl>");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        },
        {
            name: "phrasingInsideParagraph",
            description: "Ensure <p> elements contain only phrasing content and no block descendants (Esperluette: whatwg.p-phrasing).",
            supports: 1,
            test: () => {
                const blocks =
                    "address,article,aside,blockquote,details,dialog,div,dl,fieldset,figure,footer,form,h1,h2,h3,h4,h5,h6,header,hgroup,hr,main,nav,ol,p,pre,search,section,table,ul";
                const domNodes = Array.from(document.querySelectorAll(blocks.split(",").map((b) => "p " + b).join(",")));
                return { level: domNodes.length ? "fail" : "pass", domNodes };
            }
        },
        {
            name: "pictureAndFigureStructure",
            description: "Ensure <picture> has an <img> fallback after all <source> elements and <figure> has at most one <figcaption> (Esperluette: w3c.picture-order/picture-img/multiple-figcaption).",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const pic of document.querySelectorAll("picture")) {
                    let sawImg = false;
                    let badOrder = false;
                    for (const child of pic.children) {
                        if (child.tagName === "IMG") sawImg = true;
                        else if (child.tagName === "SOURCE" && sawImg) badOrder = true;
                    }
                    if (!sawImg) {
                        domNodes.push(pic);
                        issues.push("<picture> missing fallback <img>");
                    }
                    if (badOrder) {
                        domNodes.push(pic);
                        issues.push("<source> appears after <img> in <picture>");
                    }
                }
                for (const fig of document.querySelectorAll("figure")) {
                    const caps = Array.from(fig.children).filter((c) => c.tagName === "FIGCAPTION").length;
                    if (caps > 1) {
                        domNodes.push(fig);
                        issues.push("<figure> has " + caps + " <figcaption> children (max 1)");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        },
        {
            name: "labelSingleControl",
            description: "Ensure each <label> contains at most one labelable control descendant (Esperluette: whatwg.label-descendants).",
            supports: 1,
            test: () => {
                const sel = "button,input:not([type='hidden']),meter,output,progress,select,textarea";
                const domNodes = Array.from(document.querySelectorAll("label")).filter(
                    (label) => label.querySelectorAll(sel).length > 1
                );
                return { level: domNodes.length ? "fail" : "pass", domNodes };
            }
        },
        {
            name: "validTimeDatetime",
            description: "Ensure every <time datetime> uses a valid W3C date/time or duration syntax (Esperluette: w3c.invalid-datetime).",
            supports: 1,
            test: () => {
                const re =
                    /^(\d{4}(-\d{2}(-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?)?)?)?|\d{4}-W\d{2}|\d{2}-\d{2}|\d{2}:\d{2}(:\d{2}(\.\d+)?)?|P(\d+Y)?(\d+M)?(\d+W)?(\d+D)?(T(\d+H)?(\d+M)?(\d+(\.\d+)?S)?)?)$/;
                const domNodes = Array.from(document.querySelectorAll("time[datetime]")).filter((el) => {
                    const v = (el.getAttribute("datetime") || "").trim();
                    return !v || !re.test(v);
                });
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["datetime"] };
            }
        },
        {
            name: "noMetaRefresh",
            description: "Ensure the document does not use <meta http-equiv='refresh'> (Lighthouse: meta-refresh).",
            supports: 1,
            test: () => {
                const domNodes = Array.from(document.querySelectorAll("meta[http-equiv]")).filter(
                    (m) => (m.getAttribute("http-equiv") || "").trim().toLowerCase() === "refresh"
                );
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["http-equiv", "content"] };
            }
        },
        {
            name: "validMediaDimensionAttributes",
            description: "Ensure <img> and <video> width/height attributes are valid non-negative integers (Esperluette: w3c.invalid-dimension).",
            supports: 1,
            test: () => {
                const domNodes = Array.from(
                    document.querySelectorAll("img[width],img[height],video[width],video[height]")
                ).filter((el) => {
                    const w = el.getAttribute("width");
                    const h = el.getAttribute("height");
                    return (w !== null && !/^\d+$/.test(w.trim())) || (h !== null && !/^\d+$/.test(h.trim()));
                });
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["width", "height"] };
            }
        },
        {
            name: "noDuplicateMetadataElements",
            description: "W3C Nu HTML Checker: ensure <head> contains at most one <title>, <meta charset>, <meta name='description'>, and <meta name='viewport'>, with charset within the first 1024 bytes.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const specs: ReadonlyArray<readonly [string, string]> = [
                    ["head title", "<title>"],
                    ["head meta[charset]", "<meta charset>"],
                    ["head meta[name='description']", "<meta name='description'>"],
                    ["head meta[name='viewport']", "<meta name='viewport'>"]
                ];
                for (const [sel, label] of specs) {
                    const found = document.querySelectorAll(sel);
                    if (found.length > 1) {
                        for (let i = 1; i < found.length; i++) domNodes.push(found[i]);
                        issues.push("Duplicate " + label + " (" + found.length + " found)");
                    }
                }
                const csMeta = document.querySelector("head meta[charset]");
                if (csMeta && document.head) {
                    const idx = document.head.innerHTML.toLowerCase().indexOf("charset");
                    if (idx > 900) {
                        domNodes.push(csMeta);
                        issues.push("<meta charset> appears after byte " + idx + " of <head> (must be in first 1024 bytes)");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        },
        {
            name: "validFormInputAndButtonAttributes",
            description: "W3C HTML5: ensure <input> types are valid HTML5 types, numeric min <= max, <form method> is valid, and <button> inside <form> explicitly declares type.",
            supports: 1,
            test: () => {
                const validTypes = new Set(
                    "hidden text search tel url email password date month week time datetime-local number range color checkbox radio file submit image reset button".split(
                        " "
                    )
                );
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const inp of document.querySelectorAll("input")) {
                    const rawType = (inp.getAttribute("type") || "text").trim().toLowerCase();
                    if (!validTypes.has(rawType)) {
                        domNodes.push(inp);
                        issues.push("Invalid <input type='" + rawType + "'>");
                    }
                    if (rawType === "number" || rawType === "range") {
                        const mn = inp.getAttribute("min");
                        const mx = inp.getAttribute("max");
                        if (mn !== null && mx !== null && parseFloat(mn) > parseFloat(mx)) {
                            domNodes.push(inp);
                            issues.push("<input> min (" + mn + ") > max (" + mx + ")");
                        }
                    }
                }
                for (const form of document.querySelectorAll("form")) {
                    const method = (form.getAttribute("method") || "get").trim().toLowerCase();
                    if (!["get", "post", "dialog"].includes(method)) {
                        domNodes.push(form);
                        issues.push("Invalid <form method='" + method + "'>");
                    }
                    for (const btn of form.querySelectorAll("button:not([type])")) {
                        domNodes.push(btn);
                        issues.push("<button> inside <form> missing explicit type attribute");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["type", "min", "max", "method"],
                    issues
                };
            }
        },
        {
            name: "validHrefSrcAndSrcsetSyntax",
            description: "W3C Nu HTML Checker: ensure href/src have no control characters or empty src, and srcset descriptors use valid Nw/Nx syntax.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("a[href],link[href],img[src],script[src],source[src],iframe[src]")) {
                    const attr = el.hasAttribute("href") ? "href" : "src";
                    const val = (el.getAttribute(attr) || "").trim();
                    if (attr === "src" && !val) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + "> has empty src");
                    } else if (/[\x00-\x1f\x7f]/.test(val)) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + "> " + attr + " contains control character");
                    }
                }
                for (const el of document.querySelectorAll("img[srcset], source[srcset]")) {
                    const ss = (el.getAttribute("srcset") || "").trim();
                    if (!ss) {
                        domNodes.push(el);
                        issues.push("Empty srcset attribute");
                        continue;
                    }
                    for (const cand of ss.split(",")) {
                        const parts = cand.trim().split(/\s+/).filter(Boolean);
                        if (parts.length === 0 || parts.length > 2) {
                            domNodes.push(el);
                            issues.push("Malformed srcset candidate: '" + cand.trim() + "'");
                            break;
                        }
                        if (parts.length === 2 && !/^(\d+w|\d+(\.\d+)?x)$/.test(parts[1])) {
                            domNodes.push(el);
                            issues.push("Invalid srcset descriptor: '" + parts[1] + "'");
                            break;
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["href", "src", "srcset"],
                    issues
                };
            }
        },
        {
            name: "tableColumnCountConsistency",
            description: "W3C HTML5 Table Model: verify colspan/rowspan are valid integers and rows within a <table> have consistent logical column counts.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const tbl of document.querySelectorAll("table")) {
                    const rows = tbl.querySelectorAll("tr");
                    if (!rows.length) continue;
                    const spans: number[] = [];
                    const widths = new Set<number>();
                    for (const row of rows) {
                        let col = 0;
                        for (const cell of row.children) {
                            if (cell.tagName !== "TD" && cell.tagName !== "TH") continue;
                            while ((spans[col] || 0) > 0) col++;
                            let cs = cell.hasAttribute("colspan") ? parseInt(cell.getAttribute("colspan") || "", 10) : 1;
                            let rs = cell.hasAttribute("rowspan") ? parseInt(cell.getAttribute("rowspan") || "", 10) : 1;
                            if (Number.isNaN(cs) || cs < 1 || Number.isNaN(rs) || rs < 0) {
                                domNodes.push(cell);
                                issues.push("Invalid colspan/rowspan on <" + cell.tagName.toLowerCase() + ">");
                                cs = Math.max(1, cs || 1);
                                rs = Math.max(1, rs || 1);
                            }
                            for (let k = 0; k < cs; k++) {
                                if (rs > 1) spans[col + k] = (spans[col + k] || 0) + (rs - 1);
                            }
                            col += cs;
                        }
                        while ((spans[col] || 0) > 0) col++;
                        widths.add(col);
                        for (let s = 0; s < spans.length; s++) {
                            if (spans[s] > 0) spans[s]--;
                        }
                    }
                    if (widths.size > 1) {
                        domNodes.push(tbl);
                        issues.push("<table> has inconsistent row column widths: " + Array.from(widths).join(", "));
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["colspan", "rowspan"],
                    issues
                };
            }
        },
        {
            name: "svgAttributeAndUseTargetValidity",
            description: "W3C SVG 2: verify <svg viewBox> has 4 finite numbers with positive width/height, <use href='#...'> targets exist, and avoid deprecated xlink:href without href.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const svg of document.querySelectorAll("svg[viewBox]")) {
                    const vb = (svg.getAttribute("viewBox") || "").trim().split(/[\s,]+/).map(Number);
                    if (vb.length !== 4 || vb.some(Number.isNaN) || vb[2] <= 0 || vb[3] <= 0) {
                        domNodes.push(svg);
                        issues.push("Invalid SVG viewBox: '" + (svg.getAttribute("viewBox") || "") + "'");
                    }
                }
                for (const use of document.querySelectorAll("use")) {
                    const href = use.getAttribute("href");
                    const xlink = use.getAttributeNS("http://www.w3.org/1999/xlink", "href");
                    if (!href && xlink) {
                        domNodes.push(use);
                        issues.push("<use> relies on deprecated xlink:href without SVG 2 href");
                    }
                    const ref = (href || xlink || "").trim();
                    if (ref.startsWith("#") && !document.getElementById(ref.slice(1))) {
                        domNodes.push(use);
                        issues.push("<use href='" + ref + "'> target ID not found");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["viewBox", "href"],
                    issues
                };
            }
        },
        {
            name: "landmarkAndSectioningContentModels",
            description: "WHATWG HTML5: ensure <main> is not nested in article/aside/header/footer/nav, <address> contains no headings/sectioning/header/footer, and <hgroup> has one heading.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("article main,aside main,header main,footer main,nav main")) {
                    domNodes.push(el);
                    issues.push("<main> nested inside disallowed sectioning/landmark ancestor");
                }
                const badAddrSel =
                    "address h1,address h2,address h3,address h4,address h5,address h6,address header,address footer,address nav,address section,address article,address aside,address address";
                for (const el of document.querySelectorAll(badAddrSel)) {
                    domNodes.push(el);
                    issues.push("<" + el.tagName.toLowerCase() + "> disallowed inside <address>");
                }
                for (const hg of document.querySelectorAll("hgroup")) {
                    const count = hg.querySelectorAll("h1,h2,h3,h4,h5,h6").length;
                    if (count !== 1) {
                        domNodes.push(hg);
                        issues.push("<hgroup> should contain exactly 1 heading (found " + count + ")");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        },
        {
            name: "noEmptySpacerOrBrokenListElements",
            description: "W3C HTML5: flag empty <p> spacers and empty <ul>/<ol> lists (unless marked aria-live).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const p of document.querySelectorAll("p")) {
                    if (H.isHiddenByCSS(p)) continue;
                    const filled =
                        Boolean((p.textContent || "").trim()) ||
                        Boolean(p.querySelector("img,svg,picture,video,audio,canvas,input,iframe,button"));
                    if (!filled) {
                        domNodes.push(p);
                        issues.push("Empty <p> element used as spacer");
                    }
                }
                for (const list of document.querySelectorAll("ul, ol")) {
                    if (!H.isHiddenByCSS(list) && !list.hasAttribute("aria-live") && list.children.length === 0) {
                        domNodes.push(list);
                        issues.push("Empty <" + list.tagName.toLowerCase() + "> list");
                    }
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes, issues };
            }
        },
        {
            name: "webAppManifestAndThemeColor",
            description: "W3C Web App Manifest: validate <meta name='theme-color'> CSS color syntax and verify <link rel='manifest'> JSON reachability/validity if declared.",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const tc of document.querySelectorAll("head meta[name='theme-color']")) {
                    const c = (tc.getAttribute("content") || "").trim();
                    if (!c || (typeof CSS !== "undefined" && CSS.supports && !CSS.supports("color", c))) {
                        domNodes.push(tc);
                        issues.push("Invalid theme-color CSS color: '" + c + "'");
                    }
                }
                const man = document.querySelector("head link[rel='manifest'][href]");
                if (man) {
                    try {
                        const r = await H.fetchCached(new URL(man.getAttribute("href") || "", location.href).href);
                        if (!r.ok) {
                            domNodes.push(man);
                            issues.push("Web App Manifest unreachable: HTTP " + r.status);
                        } else {
                            const obj = JSON.parse(r.text) as Record<string, unknown>;
                            if (!obj.name && !obj.short_name) {
                                domNodes.push(man);
                                issues.push("Manifest JSON missing name/short_name");
                            }
                        }
                    } catch (e) {
                        domNodes.push(man);
                        issues.push("Invalid manifest JSON: " + String((e as Error)?.message || e));
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        }
    ]
};
