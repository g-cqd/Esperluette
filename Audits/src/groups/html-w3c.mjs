// Group 1: HTML & W3C / WHATWG Conformance
// Transcribes Esperluette's WHATWGValidator (+Elements) and Google Lighthouse HTML Best Practices.

export const htmlW3CGroup = {
    name: "HTML & W3C / WHATWG Conformance",
    fileName: "HTMLAndW3C.audit",
    description: "Validates HTML5 doctype, UTF-8 charset, language tags, unique IDs, valid IDREFs, WHATWG content models, and obsolete element rules.",
    supports: 1,
    tests: [
        {
            name: "doctypePresent",
            description: "Ensure the document declares a valid HTML5 <!DOCTYPE html> to avoid quirks mode (Lighthouse: doctype).",
            supports: 1,
            test: function () {
                var dt = document.doctype;
                var valid = !!(dt && dt.name && dt.name.toLowerCase() === "html" && document.compatMode === "CSS1Compat");
                return {
                    level: valid ? "pass" : "fail",
                    compatMode: document.compatMode,
                    doctype: dt ? dt.name : null
                };
            }
        },
        {
            name: "charsetUtf8",
            description: "Ensure <meta charset=\"utf-8\"> is declared in <head> (Esperluette: w3c.meta-charset, Lighthouse: charset).",
            supports: 1,
            test: function () {
                var meta = document.querySelector("head meta[charset]");
                var charset = (meta && meta.getAttribute("charset") || document.characterSet || "").toLowerCase();
                var ok = !!(meta && charset === "utf-8");
                return {
                    level: ok ? "pass" : (charset === "utf-8" ? "warn" : "fail"),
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
            test: function () {
                var titleEl = document.querySelector("head title");
                var text = (document.title || "").trim();
                return {
                    level: (titleEl && text.length > 0) ? "pass" : "fail",
                    domNodes: titleEl ? [titleEl] : (document.head ? [document.head] : []),
                    title: text
                };
            }
        },
        {
            name: "htmlLangValid",
            description: "Ensure <html> declares a valid BCP 47 lang attribute matching xml:lang if present (Esperluette: w3c.html-lang, Lighthouse: html-has-lang, html-lang-valid, html-xml-lang-mismatch).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var html = document.documentElement;
                var lang = (html.getAttribute("lang") || "").trim();
                var xmlLang = (html.getAttribute("xml:lang") || "").trim();
                var issues = [];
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
                    issues: issues
                };
            }
        },
        {
            name: "obsoleteElements",
            description: "Ensure no obsolete HTML elements (font, center, marquee, blink, strike, etc.) exist in the DOM (Esperluette: w3c.obsolete-element).",
            supports: 1,
            test: function () {
                var selector = "acronym,applet,basefont,big,blink,center,dir,font,frame,frameset,isindex,keygen,marquee,menuitem,nobr,noembed,noframes,param,plaintext,rb,rtc,strike,tt,xmp";
                var domNodes = Array.from(document.querySelectorAll(selector));
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    count: domNodes.length
                };
            }
        },
        {
            name: "uniqueValidIds",
            description: "Ensure every id attribute is non-empty, contains no whitespace, and is unique (Esperluette: w3c.invalid-id, w3c.duplicate-id, Lighthouse: duplicate-id-aria).",
            supports: 1,
            test: function () {
                var all = document.querySelectorAll("[id]");
                var seen = new Map();
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < all.length; i++) {
                    var el = all[i];
                    var id = el.getAttribute("id");
                    if (!id || /\s/.test(id)) {
                        domNodes.push(el);
                        issues.push("Invalid id: \"" + id + "\"");
                    } else if (seen.has(id)) {
                        domNodes.push(el);
                        issues.push("Duplicate id: \"" + id + "\"");
                    } else {
                        seen.set(id, el);
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["id"],
                    issues: issues
                };
            }
        },
        {
            name: "danglingIdRefs",
            description: "Ensure every for, aria-labelledby, aria-describedby, aria-controls, aria-owns, aria-activedescendant, and headers attribute references an existing id (Esperluette: w3c.dangling-idref).",
            supports: 1,
            test: function () {
                var attrs = ["for", "aria-labelledby", "aria-describedby", "aria-controls", "aria-owns", "aria-activedescendant", "headers"];
                var domNodes = [];
                var issues = [];
                var selector = attrs.map(function (a) { return "[" + a + "]"; }).join(",");
                var els = document.querySelectorAll(selector);
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    var bad = false;
                    for (var j = 0; j < attrs.length; j++) {
                        var attr = attrs[j];
                        if (attr === "for" && el.tagName !== "LABEL" && el.tagName !== "OUTPUT") continue;
                        var val = el.getAttribute(attr);
                        if (!val) continue;
                        var ids = val.trim().split(/\s+/);
                        for (var k = 0; k < ids.length; k++) {
                            if (ids[k] && !document.getElementById(ids[k])) {
                                bad = true;
                                issues.push(attr + "=\"" + ids[k] + "\" not found");
                            }
                        }
                    }
                    if (bad) domNodes.push(el);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: attrs,
                    issues: issues
                };
            }
        },
        {
            name: "interactiveNesting",
            description: "Ensure interactive elements (a, button, details, embed, iframe, label, select, textarea) are not nested inside <a> or <button> (Esperluette: whatwg.interactive-nesting).",
            supports: 1,
            test: function () {
                var sel = "a a,a button,a details,a embed,a iframe,a label,a select,a textarea,button a,button button,button details,button embed,button iframe,button label,button select,button textarea";
                var domNodes = Array.from(document.querySelectorAll(sel));
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes
                };
            }
        },
        {
            name: "landmarkNestingAndSingleMain",
            description: "Ensure at most one visible <main> landmark and no nested <header>/<footer> elements (Esperluette: whatwg.single-main, whatwg.landmark-nesting).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var mains = Array.from(document.querySelectorAll("main")).filter(function (m) { return !H.isHiddenByCSS(m); });
                var nested = Array.from(document.querySelectorAll("header header, header footer, footer header, footer footer"));
                var domNodes = [];
                var issues = [];
                if (mains.length > 1) {
                    domNodes = domNodes.concat(mains);
                    issues.push("Found " + mains.length + " visible <main> elements (max 1)");
                }
                if (nested.length) {
                    domNodes = domNodes.concat(nested);
                    issues.push("Found " + nested.length + " nested <header>/<footer> element(s)");
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "listAndDefinitionListStructure",
            description: "Ensure <ul>/<ol> only contain <li>/<script>/<template>, <li> is inside a list, and <dl> only contains <dt>/<dd>/<div>/<script>/<template> (Esperluette: whatwg.list-child, whatwg.dl-child, Lighthouse: list, listitem, definition-list, dlitem).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var lists = document.querySelectorAll("ul, ol");
                for (var i = 0; i < lists.length; i++) {
                    var kids = lists[i].children;
                    for (var j = 0; j < kids.length; j++) {
                        var t = kids[j].tagName;
                        if (t !== "LI" && t !== "SCRIPT" && t !== "TEMPLATE") {
                            domNodes.push(kids[j]);
                            issues.push("<" + lists[i].tagName.toLowerCase() + "> has invalid direct child <" + t.toLowerCase() + ">");
                        }
                    }
                }
                var lis = document.querySelectorAll("li");
                for (var k = 0; k < lis.length; k++) {
                    var p = lis[k].parentElement;
                    if (!p || (p.tagName !== "UL" && p.tagName !== "OL" && p.tagName !== "MENU")) {
                        domNodes.push(lis[k]);
                        issues.push("<li> not contained in <ul>, <ol>, or <menu>");
                    }
                }
                var dls = document.querySelectorAll("dl");
                for (var d = 0; d < dls.length; d++) {
                    var dkids = dls[d].children;
                    for (var m = 0; m < dkids.length; m++) {
                        var dt = dkids[m].tagName;
                        if (dt !== "DT" && dt !== "DD" && dt !== "DIV" && dt !== "SCRIPT" && dt !== "TEMPLATE") {
                            domNodes.push(dkids[m]);
                            issues.push("<dl> has invalid direct child <" + dt.toLowerCase() + ">");
                        }
                    }
                }
                var dtdds = document.querySelectorAll("dt, dd");
                for (var n = 0; n < dtdds.length; n++) {
                    var dp = dtdds[n].parentElement;
                    var validParent = dp && (dp.tagName === "DL" || (dp.tagName === "DIV" && dp.parentElement && dp.parentElement.tagName === "DL"));
                    if (!validParent) {
                        domNodes.push(dtdds[n]);
                        issues.push("<" + dtdds[n].tagName.toLowerCase() + "> not wrapped in <dl>");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "phrasingInsideParagraph",
            description: "Ensure <p> elements contain only phrasing content and no flow-only block descendants (Esperluette: whatwg.p-phrasing).",
            supports: 1,
            test: function () {
                var blocks = "address,article,aside,blockquote,details,dialog,div,dl,fieldset,figure,footer,form,h1,h2,h3,h4,h5,h6,header,hgroup,hr,main,nav,ol,p,pre,search,section,table,ul";
                var sel = blocks.split(",").map(function (b) { return "p " + b; }).join(",");
                var domNodes = Array.from(document.querySelectorAll(sel));
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes
                };
            }
        },
        {
            name: "pictureAndFigureStructure",
            description: "Ensure <picture> contains an <img> fallback after all <source> elements and <figure> has at most one <figcaption> (Esperluette: w3c.picture-order, w3c.picture-img, w3c.multiple-figcaption).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var pics = document.querySelectorAll("picture");
                for (var i = 0; i < pics.length; i++) {
                    var sawImg = false;
                    var badOrder = false;
                    var kids = pics[i].children;
                    for (var j = 0; j < kids.length; j++) {
                        if (kids[j].tagName === "IMG") sawImg = true;
                        else if (kids[j].tagName === "SOURCE" && sawImg) badOrder = true;
                    }
                    if (!sawImg) {
                        domNodes.push(pics[i]);
                        issues.push("<picture> missing fallback <img>");
                    }
                    if (badOrder) {
                        domNodes.push(pics[i]);
                        issues.push("<source> appears after <img> in <picture>");
                    }
                }
                var figs = document.querySelectorAll("figure");
                for (var f = 0; f < figs.length; f++) {
                    var caps = 0;
                    for (var c = 0; c < figs[f].children.length; c++) {
                        if (figs[f].children[c].tagName === "FIGCAPTION") caps++;
                    }
                    if (caps > 1) {
                        domNodes.push(figs[f]);
                        issues.push("<figure> has " + caps + " <figcaption> children (max 1)");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "labelSingleControl",
            description: "Ensure each <label> contains at most one labelable control descendant (Esperluette: whatwg.label-descendants).",
            supports: 1,
            test: function () {
                var labels = document.querySelectorAll("label");
                var domNodes = [];
                for (var i = 0; i < labels.length; i++) {
                    var controls = labels[i].querySelectorAll("button,input:not([type=hidden]),meter,output,progress,select,textarea");
                    if (controls.length > 1) domNodes.push(labels[i]);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes
                };
            }
        },
        {
            name: "validTimeDatetime",
            description: "Ensure every <time datetime=\"...\"> uses a valid W3C date/time or duration syntax (Esperluette: w3c.invalid-datetime).",
            supports: 1,
            test: function () {
                var re = /^(\d{4}(-\d{2}(-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?)?)?)?|\d{4}-W\d{2}|\d{2}-\d{2}|\d{2}:\d{2}(:\d{2}(\.\d+)?)?|P(\d+Y)?(\d+M)?(\d+W)?(\d+D)?(T(\d+H)?(\d+M)?(\d+(\.\d+)?S)?)?)$/;
                var times = document.querySelectorAll("time[datetime]");
                var domNodes = [];
                for (var i = 0; i < times.length; i++) {
                    var v = (times[i].getAttribute("datetime") || "").trim();
                    if (!v || !re.test(v)) domNodes.push(times[i]);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["datetime"]
                };
            }
        },
        {
            name: "noMetaRefresh",
            description: "Ensure the document does not use <meta http-equiv=\"refresh\"> (Lighthouse: meta-refresh).",
            supports: 1,
            test: function () {
                var metas = Array.from(document.querySelectorAll("meta[http-equiv]")).filter(function (m) {
                    return (m.getAttribute("http-equiv") || "").trim().toLowerCase() === "refresh";
                });
                return {
                    level: metas.length ? "fail" : "pass",
                    domNodes: metas,
                    domAttributes: ["http-equiv", "content"]
                };
            }
        },
        {
            name: "validMediaDimensionAttributes",
            description: "Ensure <img> and <video> width/height attributes are valid non-negative integers (Esperluette: w3c.invalid-dimension).",
            supports: 1,
            test: function () {
                var els = document.querySelectorAll("img[width], img[height], video[width], video[height]");
                var domNodes = [];
                for (var i = 0; i < els.length; i++) {
                    var w = els[i].getAttribute("width");
                    var h = els[i].getAttribute("height");
                    if ((w !== null && !/^\d+$/.test(w.trim())) || (h !== null && !/^\d+$/.test(h.trim()))) {
                        domNodes.push(els[i]);
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["width", "height"]
                };
            }
        },
        {
            name: "noDuplicateMetadataElements",
            description: "W3C Nu HTML Checker: ensure <head> contains at most one <title>, <meta charset>, <meta name=\"description\">, and <meta name=\"viewport\">, and that <meta charset> appears early in <head>.",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var checks = [
                    { sel: "head title", label: "<title>" },
                    { sel: "head meta[charset]", label: "<meta charset>" },
                    { sel: "head meta[name=\"description\"]", label: "<meta name=\"description\">" },
                    { sel: "head meta[name=\"viewport\"]", label: "<meta name=\"viewport\">" }
                ];
                for (var i = 0; i < checks.length; i++) {
                    var found = document.querySelectorAll(checks[i].sel);
                    if (found.length > 1) {
                        for (var j = 1; j < found.length; j++) domNodes.push(found[j]);
                        issues.push("Duplicate " + checks[i].label + " (" + found.length + " found)");
                    }
                }
                var csMeta = document.querySelector("head meta[charset]");
                if (csMeta && document.head) {
                    var headHtml = document.head.innerHTML;
                    var idx = headHtml.toLowerCase().indexOf("charset");
                    if (idx > 900) {
                        domNodes.push(csMeta);
                        issues.push("<meta charset> appears after byte " + idx + " of <head> (W3C requires within first 1024 bytes)");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "validFormInputAndButtonAttributes",
            description: "W3C HTML5: ensure <input> types are valid HTML5 types, numeric min <= max, <form method> is valid, and <button> inside <form> explicitly declares type.",
            supports: 1,
            test: function () {
                var validTypes = new Set("hidden text search tel url email password date month week time datetime-local number range color checkbox radio file submit image reset button".split(" "));
                var domNodes = [];
                var issues = [];
                var inputs = document.querySelectorAll("input");
                for (var i = 0; i < inputs.length; i++) {
                    var inp = inputs[i];
                    var rawType = (inp.getAttribute("type") || "text").trim().toLowerCase();
                    if (!validTypes.has(rawType)) {
                        domNodes.push(inp);
                        issues.push("Invalid <input type=\"" + rawType + "\">");
                    }
                    if (rawType === "number" || rawType === "range") {
                        var mn = inp.getAttribute("min");
                        var mx = inp.getAttribute("max");
                        if (mn !== null && mx !== null && parseFloat(mn) > parseFloat(mx)) {
                            domNodes.push(inp);
                            issues.push("<input> min (" + mn + ") > max (" + mx + ")");
                        }
                    }
                }
                var forms = document.querySelectorAll("form");
                for (var f = 0; f < forms.length; f++) {
                    var method = (forms[f].getAttribute("method") || "get").trim().toLowerCase();
                    if (method !== "get" && method !== "post" && method !== "dialog") {
                        domNodes.push(forms[f]);
                        issues.push("Invalid <form method=\"" + method + "\">");
                    }
                    var btns = forms[f].querySelectorAll("button");
                    for (var b = 0; b < btns.length; b++) {
                        if (!btns[b].hasAttribute("type")) {
                            domNodes.push(btns[b]);
                            issues.push("<button> inside <form> missing explicit type attribute");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["type", "min", "max", "method"],
                    issues: issues
                };
            }
        },
        {
            name: "validHrefSrcAndSrcsetSyntax",
            description: "W3C Nu HTML Checker: ensure href, src, and srcset attributes contain valid URLs and syntactically valid width/density descriptors (Nw / Nx).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var urlEls = document.querySelectorAll("a[href], link[href], img[src], script[src], source[src], iframe[src]");
                for (var i = 0; i < urlEls.length; i++) {
                    var el = urlEls[i];
                    var attr = el.hasAttribute("href") ? "href" : "src";
                    var val = el.getAttribute(attr);
                    if (val === null) continue;
                    var trimmed = val.trim();
                    if (attr === "src" && !trimmed) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + "> has empty src=\"\"");
                    } else if (/[\x00-\x1f\x7f]/.test(trimmed)) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + "> " + attr + " contains control character");
                    }
                }
                var srcsetEls = document.querySelectorAll("img[srcset], source[srcset]");
                for (var j = 0; j < srcsetEls.length; j++) {
                    var ss = (srcsetEls[j].getAttribute("srcset") || "").trim();
                    if (!ss) {
                        domNodes.push(srcsetEls[j]);
                        issues.push("Empty srcset attribute");
                        continue;
                    }
                    var candidates = ss.split(",");
                    for (var c = 0; c < candidates.length; c++) {
                        var parts = candidates[c].trim().split(/\s+/).filter(Boolean);
                        if (parts.length === 0 || parts.length > 2) {
                            domNodes.push(srcsetEls[j]);
                            issues.push("Malformed srcset candidate: \"" + candidates[c].trim() + "\"");
                            break;
                        }
                        if (parts.length === 2 && !/^(\d+w|\d+(\.\d+)?x)$/.test(parts[1])) {
                            domNodes.push(srcsetEls[j]);
                            issues.push("Invalid srcset descriptor: \"" + parts[1] + "\"");
                            break;
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["href", "src", "srcset"],
                    issues: issues
                };
            }
        },
        {
            name: "tableColumnCountConsistency",
            description: "W3C HTML5 Table Model: verify colspan/rowspan are positive integers and rows within a <table> do not have mismatched logical column counts.",
            supports: 1,
            test: function () {
                var tables = document.querySelectorAll("table");
                var domNodes = [];
                var issues = [];
                for (var t = 0; t < tables.length; t++) {
                    var tbl = tables[t];
                    var rows = tbl.querySelectorAll("tr");
                    if (rows.length === 0) continue;
                    var spans = [];
                    var colCounts = [];
                    for (var r = 0; r < rows.length; r++) {
                        var cells = rows[r].children;
                        var col = 0;
                        for (var c = 0; c < cells.length; c++) {
                            var cell = cells[c];
                            if (cell.tagName !== "TD" && cell.tagName !== "TH") continue;
                            while (spans[col] && spans[col] > 0) col++;
                            var csAttr = cell.getAttribute("colspan");
                            var rsAttr = cell.getAttribute("rowspan");
                            var cs = csAttr === null ? 1 : parseInt(csAttr, 10);
                            var rs = rsAttr === null ? 1 : parseInt(rsAttr, 10);
                            if (isNaN(cs) || cs < 1 || isNaN(rs) || rs < 0) {
                                domNodes.push(cell);
                                issues.push("Invalid colspan/rowspan on <" + cell.tagName.toLowerCase() + ">");
                                cs = Math.max(1, cs || 1);
                                rs = Math.max(1, rs || 1);
                            }
                            for (var k = 0; k < cs; k++) {
                                if (rs > 1) spans[col + k] = (spans[col + k] || 0) + (rs - 1);
                            }
                            col += cs;
                        }
                        while (spans[col] && spans[col] > 0) col++;
                        colCounts.push(col);
                        for (var s = 0; s < spans.length; s++) {
                            if (spans[s] > 0) spans[s]--;
                        }
                    }
                    var unique = Array.from(new Set(colCounts));
                    if (unique.length > 1) {
                        domNodes.push(tbl);
                        issues.push("<table> has inconsistent row column widths: " + unique.join(", "));
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["colspan", "rowspan"],
                    issues: issues
                };
            }
        },
        {
            name: "svgAttributeAndUseTargetValidity",
            description: "W3C SVG 2: verify <svg viewBox> has 4 finite numbers with positive width/height, every <use href=\"#...\"> resolves to an existing ID, and avoid deprecated xlink:href without href.",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var svgs = document.querySelectorAll("svg[viewBox]");
                for (var i = 0; i < svgs.length; i++) {
                    var vb = (svgs[i].getAttribute("viewBox") || "").trim().split(/[\s,]+/).map(Number);
                    if (vb.length !== 4 || vb.some(isNaN) || vb[2] <= 0 || vb[3] <= 0) {
                        domNodes.push(svgs[i]);
                        issues.push("Invalid SVG viewBox: \"" + svgs[i].getAttribute("viewBox") + "\"");
                    }
                }
                var uses = document.querySelectorAll("use");
                for (var u = 0; u < uses.length; u++) {
                    var href = uses[u].getAttribute("href");
                    var xlink = uses[u].getAttributeNS("http://www.w3.org/1999/xlink", "href");
                    if (!href && xlink) {
                        domNodes.push(uses[u]);
                        issues.push("<use> relies on deprecated xlink:href without SVG 2 href");
                    }
                    var ref = (href || xlink || "").trim();
                    if (ref.indexOf("#") === 0 && !document.getElementById(ref.slice(1))) {
                        domNodes.push(uses[u]);
                        issues.push("<use href=\"" + ref + "\"> target ID not found");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["viewBox", "href"],
                    issues: issues
                };
            }
        },
        {
            name: "landmarkAndSectioningContentModels",
            description: "WHATWG HTML5: ensure <main> is not nested inside <article>/<aside>/<header>/<footer>/<nav>, <address> contains no headings/sectioning/header/footer, and <hgroup> has one heading.",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var badMains = document.querySelectorAll("article main, aside main, header main, footer main, nav main");
                for (var i = 0; i < badMains.length; i++) {
                    domNodes.push(badMains[i]);
                    issues.push("<main> nested inside disallowed sectioning/landmark ancestor");
                }
                var badAddr = document.querySelectorAll("address h1, address h2, address h3, address h4, address h5, address h6, address header, address footer, address nav, address section, address article, address aside, address address");
                for (var j = 0; j < badAddr.length; j++) {
                    domNodes.push(badAddr[j]);
                    issues.push("<" + badAddr[j].tagName.toLowerCase() + "> disallowed inside <address>");
                }
                var hgroups = document.querySelectorAll("hgroup");
                for (var k = 0; k < hgroups.length; k++) {
                    var hs = hgroups[k].querySelectorAll("h1,h2,h3,h4,h5,h6");
                    if (hs.length !== 1) {
                        domNodes.push(hgroups[k]);
                        issues.push("<hgroup> should contain exactly 1 heading (found " + hs.length + ")");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "noEmptySpacerOrBrokenListElements",
            description: "W3C HTML5: flag empty <p> spacers and empty <ul>/<ol> lists (unless marked aria-live for dynamic updates).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var ps = document.querySelectorAll("p");
                for (var i = 0; i < ps.length; i++) {
                    if (H.isHiddenByCSS(ps[i])) continue;
                    var hasContent = (ps[i].textContent || "").trim().length > 0 || ps[i].querySelector("img,svg,picture,video,audio,canvas,input,iframe,button");
                    if (!hasContent) {
                        domNodes.push(ps[i]);
                        issues.push("Empty <p> element used as spacer");
                    }
                }
                var lists = document.querySelectorAll("ul, ol");
                for (var j = 0; j < lists.length; j++) {
                    if (H.isHiddenByCSS(lists[j]) || lists[j].hasAttribute("aria-live")) continue;
                    if (lists[j].children.length === 0) {
                        domNodes.push(lists[j]);
                        issues.push("Empty <" + lists[j].tagName.toLowerCase() + "> list");
                    }
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "webAppManifestAndThemeColor",
            description: "W3C Web App Manifest: validate <meta name=\"theme-color\"> CSS color syntax and verify <link rel=\"manifest\"> JSON reachability/validity if declared.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var tcs = document.querySelectorAll("head meta[name=\"theme-color\"]");
                for (var i = 0; i < tcs.length; i++) {
                    var c = (tcs[i].getAttribute("content") || "").trim();
                    if (!c || (typeof CSS !== "undefined" && CSS.supports && !CSS.supports("color", c))) {
                        domNodes.push(tcs[i]);
                        issues.push("Invalid theme-color CSS color: \"" + c + "\"");
                    }
                }
                var man = document.querySelector("head link[rel=\"manifest\"][href]");
                if (man) {
                    try {
                        var u = new URL(man.getAttribute("href"), location.href);
                        var r = await H.fetchCached(u.href, { method: "GET" });
                        if (!r.ok) {
                            domNodes.push(man);
                            issues.push("Web App Manifest unreachable: HTTP " + r.status);
                        } else {
                            var obj = JSON.parse(r.text);
                            if (!obj.name && !obj.short_name) {
                                domNodes.push(man);
                                issues.push("Manifest JSON missing name/short_name");
                            }
                        }
                    } catch (e) {
                        domNodes.push(man);
                        issues.push("Invalid manifest JSON: " + String(e.message || e));
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        }
    ]
};
