import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 2: Accessibility — WCAG 2.1/2.2 AA & AAA, WAI-ARIA 1.2, Safari Accessibility.audit & axe-core 4.14 (31 checks)
 */
export const accessibilityGroup: AuditGroupSpec = {
    name: "Accessibility (WCAG 2.1/2.2, WAI-ARIA & Safari + Lighthouse)",
    fileName: "Accessibility.audit",
    description:
        "Combines Apple Safari Accessibility checks, Esperluette WCAG 2.5.3/4.1.2/1.3.1/2.4.4 gates, and Google Lighthouse / axe-core 4.14 accessibility audits.",
    supports: 1,
    tests: [
        {
            name: "ariaRequiredChildren",
            description: "Ensure composite WAI-ARIA container roles contain their required owned elements (Safari Accessibility.audit + Lighthouse: aria-required-children).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const relationships: Readonly<Record<string, readonly string[]>> = {
                    menu: ["menuitem", "menuitemcheckbox", "menuitemradio"],
                    menubar: ["menuitem", "menuitemcheckbox", "menuitemradio"],
                    grid: ["row", "rowgroup"],
                    rowgroup: ["row"],
                    table: ["row", "rowgroup"],
                    listbox: ["option"],
                    tree: ["treeitem", "group"],
                    radiogroup: ["radio"],
                    feed: ["article"],
                    tablist: ["tab"],
                    row: ["cell", "gridcell", "columnheader", "rowheader"],
                    list: ["listitem", "group"],
                    combobox: ["textbox", "listbox", "tree", "grid", "dialog"]
                };
                const failNodes: Element[] = [];
                const warnNodes: Element[] = [];
                const issues: string[] = [];
                const hasDescendantRole = (node: ChildNode | null, expected: readonly string[]): boolean => {
                    for (let c = node; c; c = c.nextSibling) {
                        if (c.nodeType === 1 && !H.isHiddenFromAT(c as Element)) {
                            const r = H.getAXProps(c as Element).role;
                            if (r && expected.includes(r)) return true;
                            if (c.firstChild && hasDescendantRole(c.firstChild, expected)) return true;
                        }
                    }
                    return false;
                };
                for (const [role, expected] of Object.entries(relationships)) {
                    for (const parent of H.getElementsByRole(role)) {
                        if (H.isHiddenFromAT(parent)) continue;
                        if (role === "combobox" && (parent.tagName === "INPUT" || parent.tagName === "SELECT")) continue;
                        if (!hasDescendantRole(parent.firstChild, expected)) {
                            (role === "list" ? warnNodes : failNodes).push(parent);
                            issues.push("role='" + role + "' missing required child (" + expected.join("|") + ")");
                        }
                    }
                }
                return {
                    level: failNodes.length ? "fail" : warnNodes.length ? "warn" : "pass",
                    domNodes: [...failNodes, ...warnNodes],
                    domAttributes: ["role"],
                    issues
                };
            }
        },
        {
            name: "ariaRequiredParent",
            description: "Ensure child ARIA roles are contained inside their required parent role (Lighthouse: aria-required-parent).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const requiredParents: Readonly<Record<string, readonly string[]>> = {
                    listitem: ["list", "group"],
                    menuitem: ["menu", "menubar", "group"],
                    menuitemcheckbox: ["menu", "menubar", "group"],
                    menuitemradio: ["menu", "menubar", "group"],
                    option: ["listbox", "group"],
                    tab: ["tablist"],
                    row: ["table", "grid", "treegrid", "rowgroup"],
                    cell: ["row"],
                    gridcell: ["row"],
                    columnheader: ["row"],
                    rowheader: ["row"],
                    treeitem: ["tree", "group"]
                };
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const [role, parents] of Object.entries(requiredParents)) {
                    for (const el of H.getElementsByRole(role)) {
                        if (H.isHiddenFromAT(el)) continue;
                        let found = false;
                        for (let cur = el.parentElement; cur; cur = cur.parentElement) {
                            const pr = H.getAXProps(cur).role;
                            if (pr && parents.includes(pr)) {
                                found = true;
                                break;
                            }
                        }
                        if (!found) {
                            domNodes.push(el);
                            issues.push("role='" + role + "' missing required parent (" + parents.join("|") + ")");
                        }
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["role"], issues };
            }
        },
        {
            name: "ariaValidRolesAndAttributes",
            description: "Ensure WAI-ARIA roles are valid/non-deprecated, aria-labelledby is spelled correctly, and aria-* attributes/values are valid (Safari + Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const validRoles = new Set(
                    "alert alertdialog application article banner blockquote button caption cell checkbox code columnheader combobox complementary contentinfo definition deletion dialog document emphasis feed figure form generic grid gridcell group heading img insertion link list listbox listitem log main marquee math menu menubar menuitem menuitemcheckbox menuitemradio meter navigation none note option paragraph presentation progressbar radio radiogroup region row rowgroup rowheader scrollbar search searchbox separator slider spinbutton status strong subscript superscript switch tab table tablist tabpanel term textbox time timer toolbar tooltip tree treegrid treeitem".split(
                        " "
                    )
                );
                const deprecatedRoles = new Set(["directory"]);
                const validAria = new Set(
                    "aria-activedescendant aria-atomic aria-autocomplete aria-braillelabel aria-brailleroledescription aria-busy aria-checked aria-colcount aria-colindex aria-colindextext aria-colspan aria-controls aria-current aria-describedby aria-description aria-details aria-disabled aria-dropeffect aria-errormessage aria-expanded aria-flowto aria-grabbed aria-haspopup aria-hidden aria-invalid aria-keyshortcuts aria-label aria-labelledby aria-level aria-live aria-modal aria-multiline aria-multiselectable aria-orientation aria-owns aria-placeholder aria-posinset aria-pressed aria-readonly aria-relevant aria-required aria-roledescription aria-rowcount aria-rowindex aria-rowindextext aria-rowspan aria-selected aria-setsize aria-sort aria-valuemax aria-valuemin aria-valuenow aria-valuetext".split(
                        " "
                    )
                );
                const boolAttrs = new Set([
                    "aria-atomic", "aria-busy", "aria-disabled", "aria-hidden",
                    "aria-modal", "aria-multiline", "aria-multiselectable", "aria-readonly", "aria-required"
                ]);
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("*")) {
                    let bad = false;
                    const roleAttr = el.getAttribute("role");
                    if (roleAttr !== null) {
                        const tokens = roleAttr.trim().toLowerCase().split(/\s+/).filter(Boolean);
                        if (!tokens.length) {
                            bad = true;
                            issues.push("Empty role attribute");
                        }
                        for (const token of tokens) {
                            if (deprecatedRoles.has(token)) {
                                bad = true;
                                issues.push("Deprecated ARIA role: " + token);
                            } else if (!validRoles.has(token)) {
                                bad = true;
                                issues.push("Invalid ARIA role: " + token);
                            }
                        }
                    }
                    for (const attr of Array.from(el.attributes)) {
                        const name = attr.name.toLowerCase();
                        const val = attr.value.trim();
                        if (name === "aria-labeledby") {
                            bad = true;
                            issues.push("Misspelled aria-labeledby (use aria-labelledby)");
                        } else if (name.startsWith("aria-")) {
                            if (!validAria.has(name)) {
                                bad = true;
                                issues.push("Unknown ARIA attribute: " + name);
                            } else if (boolAttrs.has(name) && val !== "true" && val !== "false") {
                                bad = true;
                                issues.push("Invalid boolean value " + name + "='" + val + "'");
                            }
                        }
                    }
                    if (bad) domNodes.push(el);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["role", "aria-labeledby", "aria-labelledby", "aria-hidden"],
                    issues
                };
            }
        },
        {
            name: "ariaNamingProhibitedAndPresentationConflict",
            description: "Ensure aria-label/labelledby are not placed on naming-prohibited generic elements and role=none/presentation has no focusability conflict (Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const prohibitedTags = new Set("span div p strong em code sub sup del ins b i s small u caption".split(" "));
                const prohibitedRoles = new Set(
                    "caption code deletion emphasis generic insertion none paragraph presentation strong subscript superscript".split(" ")
                );
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("[aria-label],[aria-labelledby],[role='none'],[role='presentation']")) {
                    const tag = el.tagName.toLowerCase();
                    const role = (el.getAttribute("role") || "").trim().toLowerCase();
                    const hasNaming = el.hasAttribute("aria-label") || el.hasAttribute("aria-labelledby");
                    if (hasNaming && ((role && prohibitedRoles.has(role)) || (!role && prohibitedTags.has(tag)))) {
                        domNodes.push(el);
                        issues.push("Naming prohibited on <" + tag + (role ? " role='" + role + "'" : "") + ">");
                    }
                    if (role === "none" || role === "presentation") {
                        const tab = el.getAttribute("tabindex");
                        if (tab !== null && parseInt(tab, 10) >= 0) {
                            domNodes.push(el);
                            issues.push("role='" + role + "' conflict: element is focusable (tabindex=" + tab + ")");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["role", "aria-label", "aria-labelledby", "tabindex"],
                    issues
                };
            }
        },
        {
            name: "ariaHiddenUsage",
            description: "Ensure aria-hidden values are valid, body is not aria-hidden='true', no focusable element is inside aria-hidden='true', and warn on aria-hidden='false' (Safari + Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const fails: Element[] = [];
                const warns: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("[aria-hidden]:not([aria-hidden='true']):not([aria-hidden='false'])")) {
                    fails.push(el);
                    issues.push("Invalid aria-hidden value: '" + (el.getAttribute("aria-hidden") || "") + "'");
                }
                if (document.body?.getAttribute("aria-hidden") === "true") {
                    fails.push(document.body);
                    issues.push("<body> has aria-hidden='true'");
                }
                const focusSel = "a[href],button,input:not([type='hidden']),select,textarea,[tabindex]";
                for (const tree of document.querySelectorAll("[aria-hidden='true']")) {
                    if (H.isHiddenByCSS(tree)) continue;
                    const candidates = [...(tree.matches(focusSel) ? [tree] : []), ...Array.from(tree.querySelectorAll(focusSel))];
                    for (const f of candidates) {
                        if (H.isHiddenByCSS(f) || (f as HTMLButtonElement).disabled) continue;
                        const ti = f.getAttribute("tabindex");
                        if (ti !== null && parseInt(ti, 10) < 0) continue;
                        fails.push(f);
                        issues.push("Focusable <" + f.tagName.toLowerCase() + "> inside aria-hidden='true'");
                    }
                }
                for (const el of document.querySelectorAll("[aria-hidden='false']")) {
                    warns.push(el);
                    issues.push("Avoid aria-hidden='false' (redundant/inconsistent)");
                }
                return {
                    level: fails.length ? "fail" : warns.length ? "warn" : "pass",
                    domNodes: [...fails, ...warns],
                    domAttributes: ["aria-hidden", "tabindex"],
                    issues
                };
            }
        },
        {
            name: "landmarksBannersAndSkipLink",
            description: "Ensure one <main> landmark, at most one banner landmark, and a valid skip link targeting an existing landmark ID (Safari + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const mains = H.getElementsByRole("main").filter((el) => !H.isHiddenFromAT(el));
                const banners = H.getElementsByRole("banner").filter((el) => !H.isHiddenFromAT(el));
                const domNodes: Element[] = [];
                const issues: string[] = [];
                let hasFail = false;
                if (mains.length === 0) {
                    hasFail = true;
                    issues.push("Missing <main> / role='main' landmark");
                } else if (mains.length > 1) {
                    hasFail = true;
                    domNodes.push(...mains);
                    issues.push("Multiple main landmarks (" + mains.length + ")");
                }
                if (banners.length > 1) {
                    hasFail = true;
                    domNodes.push(...banners);
                    issues.push("Multiple banner landmarks (" + banners.length + ")");
                }
                const firstSkip = document.querySelector("a[href^='#']");
                const targetId = (firstSkip?.getAttribute("href") || "").slice(1);
                const hasValidSkipLink = Boolean(targetId && document.getElementById(targetId));
                return {
                    level: hasFail ? "fail" : hasValidSkipLink ? "pass" : "warn",
                    domNodes,
                    domAttributes: ["role", "href", "id"],
                    mainCount: mains.length,
                    bannerCount: banners.length,
                    hasValidSkipLink,
                    issues
                };
            }
        },
        {
            name: "multipleLiveRegions",
            description: "Warn when multiple ARIA live regions exist on the page (Safari: testForMultipleLiveRegions).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const set = new Set<Element>();
                for (const role of ["alert", "log", "status", "marquee", "timer"]) {
                    for (const el of H.getElementsByRole(role)) set.add(el);
                }
                for (const el of document.querySelectorAll("[aria-live='polite'],[aria-live='assertive']")) set.add(el);
                const domNodes = Array.from(set);
                return {
                    level: domNodes.length > 1 ? "warn" : "pass",
                    domNodes: domNodes.length > 1 ? domNodes : [],
                    domAttributes: ["aria-live", "role"]
                };
            }
        },
        {
            name: "headingHierarchyAndSingleH1",
            description: "Ensure exactly one <h1> exists, no heading is empty, and heading levels do not skip (Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const headings = Array.from(document.querySelectorAll("h1,h2,h3,h4,h5,h6,[role='heading']")).filter(
                    (el) => !H.isHiddenFromAT(el)
                );
                const h1s: Element[] = [];
                const failNodes: Element[] = [];
                const warnNodes: Element[] = [];
                const issues: string[] = [];
                let lastLevel = 0;
                for (const el of headings) {
                    const level = /^H([1-6])$/.test(el.tagName)
                        ? parseInt(el.tagName.slice(1), 10)
                        : parseInt(el.getAttribute("aria-level") || "2", 10);
                    if (level === 1) h1s.push(el);
                    if (!H.accessibleName(el)) {
                        failNodes.push(el);
                        issues.push("Empty heading <" + el.tagName.toLowerCase() + ">");
                    }
                    if (lastLevel > 0 && level > lastLevel + 1) {
                        warnNodes.push(el);
                        issues.push("Heading level skipped from h" + lastLevel + " to h" + level);
                    }
                    lastLevel = level;
                }
                if (h1s.length !== 1) {
                    failNodes.push(...h1s);
                    issues.push("Expected exactly 1 <h1>, found " + h1s.length);
                }
                return {
                    level: failNodes.length ? "fail" : warnNodes.length ? "warn" : "pass",
                    domNodes: [...failNodes, ...warnNodes],
                    h1Count: h1s.length,
                    totalHeadings: headings.length,
                    issues
                };
            }
        },
        {
            name: "accessibleLinkNames",
            description: "Ensure every visible link has a discernible accessible name (Safari: testForLinkLabels, Lighthouse: link-name).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes = H.getElementsByRole("link").filter((link) => {
                    const p = H.getAXProps(link);
                    return !p.hidden && !(p.label && p.label.trim());
                });
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["href", "aria-label", "aria-labelledby", "title"]
                };
            }
        },
        {
            name: "accessibleButtonDialogAndWidgetNames",
            description: "Ensure buttons, dialogs, menu items, toggles, meters, progressbars, tooltips, and treeitems have accessible names (Safari + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const roles = [
                    "button", "dialog", "alertdialog", "menuitem", "menuitemcheckbox", "menuitemradio",
                    "checkbox", "switch", "radio", "meter", "progressbar", "tooltip", "treeitem"
                ];
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const seen = new Set<Element>();
                for (const role of roles) {
                    for (const el of H.getElementsByRole(role)) {
                        if (seen.has(el) || H.isHiddenFromAT(el)) continue;
                        seen.add(el);
                        const p = H.getAXProps(el);
                        if (!p.hidden && !(p.label && p.label.trim())) {
                            domNodes.push(el);
                            issues.push("role='" + role + "' (<" + el.tagName.toLowerCase() + ">) missing accessible name");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["aria-label", "aria-labelledby", "title", "role"],
                    issues
                };
            }
        },
        {
            name: "accessibleImagesAndMediaAlt",
            description: "Ensure <img>, role='img', <input type=image>, <object>, and <video> provide alt text / caption tracks without duplicating adjacent link text (Safari + Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const img of document.querySelectorAll("img")) {
                    if (H.isHiddenFromAT(img)) continue;
                    const alt = img.getAttribute("alt");
                    if (alt === null) {
                        domNodes.push(img);
                        issues.push("<img> missing alt attribute");
                    } else if (alt.trim()) {
                        const link = img.closest("a");
                        if (link) {
                            const remainder = H.visibleText(link).replace(alt.trim(), "").trim();
                            if (remainder && remainder.toLowerCase() === alt.trim().toLowerCase()) {
                                domNodes.push(img);
                                issues.push("Redundant img alt duplicates adjacent link text: '" + alt.trim() + "'");
                            }
                        }
                    }
                }
                for (const el of document.querySelectorAll("[role='img'],input[type='image'],object")) {
                    if (!H.isHiddenFromAT(el) && !H.accessibleName(el)) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + "> missing accessible text");
                    }
                }
                for (const v of document.querySelectorAll("video")) {
                    if (v.muted && v.autoplay && v.loop) continue;
                    if (!v.querySelector("track[kind='captions']")) {
                        domNodes.push(v);
                        issues.push("<video> missing <track kind='captions'>");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["alt", "aria-label", "aria-labelledby", "role"],
                    issues
                };
            }
        },
        {
            name: "formControlLabelsAndVisibility",
            description: "Ensure every accessible form control has a visible associated <label> (catching hidden labels on active sr-only inputs), no conflicting multiple labels, and valid autocomplete (Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const exempt = new Set(["hidden", "submit", "reset", "button", "image"]);
                const validAc = new Set(
                    "off on name honorific-prefix given-name additional-name family-name honorific-suffix nickname email username new-password current-password one-time-code organization-title organization street-address address-line1 address-line2 address-line3 address-level4 address-level3 address-level2 address-level1 country country-name postal-code cc-name cc-given-name cc-additional-name cc-family-name cc-number cc-exp cc-exp-month cc-exp-year cc-csc cc-type transaction-currency transaction-amount language bday bday-day bday-month bday-year sex tel tel-country-code tel-national tel-area-code tel-local tel-extension impp url photo webauthn".split(
                        " "
                    )
                );
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const allLabels = Array.from(document.querySelectorAll("label[for]"));
                for (const el of document.querySelectorAll("input, select, textarea")) {
                    if (el.tagName === "INPUT" && exempt.has((el.getAttribute("type") || "text").toLowerCase())) continue;
                    if (H.isHiddenFromAT(el)) continue;
                    const hasAria = Boolean((el.getAttribute("aria-label") || "").trim() || (el.getAttribute("aria-labelledby") || "").trim());
                    const visibleLabels: Element[] = [];
                    const hiddenLabels: Element[] = [];
                    if (el.id) {
                        for (const lbl of allLabels) {
                            if (lbl.getAttribute("for") === el.id) {
                                (H.isHiddenByCSS(lbl) ? hiddenLabels : visibleLabels).push(lbl);
                            }
                        }
                    }
                    const wrap = el.closest("label");
                    if (wrap && !visibleLabels.includes(wrap)) {
                        (H.isHiddenByCSS(wrap) ? hiddenLabels : visibleLabels).push(wrap);
                    }
                    if (!hasAria && visibleLabels.length === 0) {
                        domNodes.push(el);
                        issues.push(
                            H.selectorHint(el) +
                                (hiddenLabels.length
                                    ? " has only hidden <label> while input remains in accessibility tree"
                                    : " has no associated <label> or aria-label")
                        );
                    }
                    if (visibleLabels.length > 1) {
                        domNodes.push(el);
                        issues.push(H.selectorHint(el) + " has " + visibleLabels.length + " visible <label> elements");
                    }
                    const ac = (el.getAttribute("autocomplete") || "").trim();
                    if (ac) {
                        const tokens = ac.toLowerCase().split(/\s+/);
                        if (!validAc.has(tokens[tokens.length - 1])) {
                            domNodes.push(el);
                            issues.push("Invalid autocomplete token: '" + ac + "'");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["id", "for", "aria-label", "aria-labelledby", "autocomplete"],
                    issues
                };
            }
        },
        {
            name: "labelContentNameMismatch",
            description: "WCAG 2.5.3 (Label in Name): ensure interactive controls with explicit aria-label contain their visible alphanumeric text verbatim (Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const sel = "a[aria-label],button[aria-label],[role='link'][aria-label],[role='button'][aria-label]";
                for (const el of document.querySelectorAll(sel)) {
                    if (H.isHiddenFromAT(el)) continue;
                    const rawAria = (el.getAttribute("aria-label") || "").trim();
                    const ariaNorm = H.normalizeAlphaNum(rawAria);
                    const visNorm = H.normalizeAlphaNum(H.visibleText(el));
                    if (visNorm && ariaNorm && !ariaNorm.includes(visNorm)) {
                        domNodes.push(el);
                        issues.push("aria-label '" + rawAria + "' does not contain visible text '" + visNorm + "'");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["aria-label"], issues };
            }
        },
        {
            name: "colorContrastWCAG",
            description: "Verify visible text foreground against composited background color meets WCAG 2.1 AA contrast (>= 4.5:1 normal, >= 3.0:1 large/bold) (Esperluette + AemiCSS + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                let checked = 0;
                const walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
                const visited = new Set<Element>();
                let node: Node | null;
                while ((node = walker.nextNode())) {
                    const text = (node.nodeValue || "").trim();
                    const el = node.parentElement;
                    if (!text || !el || visited.has(el)) continue;
                    visited.add(el);
                    if (["SCRIPT", "STYLE", "NOSCRIPT"].includes(el.tagName)) continue;
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el)) continue;
                    const cs = getComputedStyle(el);
                    if (parseFloat(cs.opacity) < 0.05) continue;
                    const fg = H.parseColor(cs.color);
                    const bg = H.effectiveBackground(el);
                    if (!fg || !bg) continue;
                    checked++;
                    const fontSize = parseFloat(cs.fontSize) || 16;
                    const fontWeight = parseInt(cs.fontWeight, 10) || 400;
                    const minRatio = fontSize >= 24 || (fontSize >= 18.66 && fontWeight >= 700) ? 3.0 : 4.5;
                    const ratio = H.contrastRatio(fg, bg);
                    if (ratio + 0.05 < minRatio) {
                        domNodes.push(el);
                        if (issues.length < 25) {
                            issues.push(
                                H.selectorHint(el) + " ratio " + ratio.toFixed(2) + ":1 < " + minRatio + ":1 ('" + text.slice(0, 32) + "')"
                            );
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes.slice(0, 30),
                    checkedElements: checked,
                    failingCount: domNodes.length,
                    issues
                };
            }
        },
        {
            name: "linkDistinguishableInText",
            description: "Ensure links embedded in prose blocks are distinguishable without relying solely on color (Lighthouse: link-in-text-block).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                for (const a of document.querySelectorAll("p a[href],blockquote a[href],li a[href]")) {
                    if (!H.isVisuallyRendered(a) || a.closest("nav,header,footer")) continue;
                    const p = a.parentElement;
                    if (!p) continue;
                    let directText = "";
                    for (let n = p.firstChild; n; n = n.nextSibling) {
                        if (n.nodeType === 3) directText += n.nodeValue || "";
                    }
                    if (directText.trim().length < 8) continue;
                    const acs = getComputedStyle(a);
                    const pcs = getComputedStyle(p);
                    const hasDecor = Boolean(acs.textDecorationLine && acs.textDecorationLine !== "none");
                    const hasBorder = parseFloat(acs.borderBottomWidth) > 0;
                    const boldDiff = (parseInt(acs.fontWeight, 10) || 400) >= (parseInt(pcs.fontWeight, 10) || 400) + 200;
                    if (hasDecor || hasBorder || boldDiff) continue;
                    const c1 = H.parseColor(acs.color);
                    const c2 = H.parseColor(pcs.color);
                    if (c1 && c2 && H.contrastRatio(c1, c2) >= 3.0) continue;
                    domNodes.push(a);
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes, domAttributes: ["href"] };
            }
        },
        {
            name: "keyboardFocusTabindexAndAccesskeys",
            description: "Ensure no element uses tabindex > 0 and all accesskey values are unique (Lighthouse: tabindex, accesskeys).",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("[tabindex]")) {
                    const v = parseInt(el.getAttribute("tabindex") || "", 10);
                    if (!Number.isNaN(v) && v > 0) {
                        domNodes.push(el);
                        issues.push("Positive tabindex='" + v + "' disrupts natural focus order");
                    }
                }
                const seen = new Set<string>();
                for (const el of document.querySelectorAll("[accesskey]")) {
                    const k = (el.getAttribute("accesskey") || "").trim().toLowerCase();
                    if (k && seen.has(k)) {
                        domNodes.push(el);
                        issues.push("Duplicate accesskey='" + k + "'");
                    }
                    if (k) seen.add(k);
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["tabindex", "accesskey"], issues };
            }
        },
        {
            name: "touchTargetSize",
            description: "Verify interactive targets meet WCAG 2.2 SC 2.5.8 minimum 24x24 CSS px size or satisfy the 24px spacing exception (Lighthouse: target-size).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const sel = "a[href],button,input:not([type='hidden']),select,summary,[role='button'],[role='link'],[role='tab']";
                const boxes: Array<{ el: Element; r: DOMRect; cx: number; cy: number }> = [];
                for (const el of document.querySelectorAll(sel)) {
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el) || getComputedStyle(el).display === "inline") continue;
                    const r = el.getBoundingClientRect();
                    if (r.width > 0 && r.height > 0) boxes.push({ el, r, cx: r.left + r.width / 2, cy: r.top + r.height / 2 });
                }
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (let a = 0; a < boxes.length; a++) {
                    const item = boxes[a];
                    if (item.r.width >= 23.5 && item.r.height >= 23.5) continue;
                    let crowded = false;
                    for (let b = 0; b < boxes.length; b++) {
                        if (a === b) continue;
                        const o = boxes[b].r;
                        const dx = item.cx - Math.max(o.left, Math.min(item.cx, o.right));
                        const dy = item.cy - Math.max(o.top, Math.min(item.cy, o.bottom));
                        if (dx * dx + dy * dy < 144) {
                            crowded = true;
                            break;
                        }
                    }
                    if (crowded) {
                        domNodes.push(item.el);
                        if (issues.length < 20) {
                            issues.push(
                                H.selectorHint(item.el) + " is " + Math.round(item.r.width) + "x" + Math.round(item.r.height) + "px and crowded (< 24px clearance)"
                            );
                        }
                    }
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes: domNodes.slice(0, 25), issues };
            }
        },
        {
            name: "viewportZoomAllowed",
            description: "Ensure <meta name='viewport'> does not set user-scalable=no or maximum-scale < 5 (Lighthouse: meta-viewport).",
            supports: 1,
            test: () => {
                const meta = document.querySelector("meta[name='viewport']");
                if (!meta) return { level: "warn", issues: ["Missing <meta name='viewport'>"] };
                const content = (meta.getAttribute("content") || "").toLowerCase();
                const issues: string[] = [];
                if (/user-scalable\s*=\s*(no|0)/.test(content)) issues.push("user-scalable=no blocks pinch-to-zoom");
                const m = content.match(/maximum-scale\s*=\s*([\d.]+)/);
                if (m && parseFloat(m[1]) < 5) issues.push("maximum-scale=" + m[1] + " (< 5) restricts zoom");
                return {
                    level: issues.length ? "fail" : "pass",
                    domNodes: issues.length ? [meta] : [],
                    domAttributes: ["content"],
                    content,
                    issues
                };
            }
        },
        {
            name: "tablesAndFramesAccessibility",
            description: "Ensure <iframe>/<frame> elements have non-empty titles and <table> markup has proper captions/headers (Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const frame of document.querySelectorAll("iframe, frame")) {
                    if (H.isHiddenFromAT(frame)) continue;
                    const title = (frame.getAttribute("title") || frame.getAttribute("aria-label") || "").trim();
                    if (!title) {
                        domNodes.push(frame);
                        issues.push("<" + frame.tagName.toLowerCase() + "> missing title attribute");
                    }
                }
                for (const tbl of document.querySelectorAll("table")) {
                    const role = tbl.getAttribute("role");
                    if (role === "presentation" || role === "none") continue;
                    const summary = (tbl.getAttribute("summary") || "").trim();
                    const cap = tbl.querySelector("caption");
                    if (summary && cap && summary.toLowerCase() === (cap.textContent || "").trim().toLowerCase()) {
                        domNodes.push(tbl);
                        issues.push("<table> summary duplicates <caption>");
                    }
                    if (tbl.querySelectorAll("tr").length >= 3 && tbl.querySelectorAll("th").length === 0) {
                        domNodes.push(tbl);
                        issues.push("Large data <table> has no <th> header cells");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["title", "summary"], issues };
            }
        },
        {
            name: "validDescendantLangAttributes",
            description: "Ensure every descendant [lang] attribute uses a valid BCP 47 language code (Lighthouse: valid-lang).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes = Array.from(document.querySelectorAll("body [lang]")).filter(
                    (el) => !H.isBCP47(el.getAttribute("lang"))
                );
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["lang"] };
            }
        },
        {
            name: "focusVisibleIndicatorNotSuppressed",
            description: "WCAG 2.4.7 / 2.4.11: ensure stylesheets do not suppress :focus/:focus-visible outlines without a visible fallback.",
            supports: 1,
            test: async () => {
                const allCSS = await WebInspectorAudit.H.allCssText();
                const hasFocusVisibleStyle = /:focus-visible\s*\{[^}]*(outline|box-shadow|border)/i.test(allCSS);
                const issues: string[] = [];
                const re = /([^{};]*:focus(?:-visible)?[^{]*)\{([^}]*)\}/gi;
                let m: RegExpExecArray | null;
                while ((m = re.exec(allCSS)) !== null) {
                    const sel = m[1].trim();
                    const body = m[2];
                    if (/:focus:not\(:focus-visible\)/i.test(sel)) continue;
                    const killsOutline =
                        /outline\s*:\s*(none|0)(?:\s|;|$)/i.test(body) || /outline-style\s*:\s*none/i.test(body);
                    if (!killsOutline) continue;
                    const hasFallback = /(box-shadow|border|background|outline-color|outline-width)\s*:/i.test(body);
                    if (!hasFallback && !(/:focus\b/i.test(sel) && !/:focus-visible/i.test(sel) && hasFocusVisibleStyle)) {
                        issues.push("Focus outline suppressed without fallback on '" + sel.slice(0, 80) + "'");
                    }
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    hasFocusVisibleRule: hasFocusVisibleStyle,
                    issues: issues.slice(0, 15)
                };
            }
        },
        {
            name: "nonTextContrastWCAG1411",
            description: "WCAG 2.1 SC 1.4.11 (Non-text Contrast): verify visible UI controls have >= 3.0:1 boundary or surface contrast against adjacent background.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                let checked = 0;
                for (const el of document.querySelectorAll("button,input:not([type='hidden']),select,textarea")) {
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el) || (el as HTMLButtonElement).disabled) continue;
                    const cs = getComputedStyle(el);
                    const parentBg = H.effectiveBackground(el.parentElement || document.body);
                    if (!parentBg) continue;
                    const selfBg = H.parseColor(cs.backgroundColor);
                    const borderC = (parseFloat(cs.borderTopWidth) || 0) > 0 ? H.parseColor(cs.borderTopColor) : null;
                    let best = 0;
                    if (selfBg && selfBg[3] > 0.05) best = Math.max(best, H.contrastRatio(selfBg, parentBg));
                    if (borderC && borderC[3] > 0.05) best = Math.max(best, H.contrastRatio(borderC, parentBg));
                    if (best === 0) continue;
                    checked++;
                    if (best + 0.05 < 3.0) {
                        domNodes.push(el);
                        issues.push(H.selectorHint(el) + " UI boundary contrast " + best.toFixed(2) + ":1 < 3.0:1 (WCAG 1.4.11)");
                    }
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes, checkedControls: checked, issues };
            }
        },
        {
            name: "textSpacingAndReflowWCAG1412",
            description: "WCAG 2.1 SC 1.4.10 / 1.4.12: flag text blocks clipped vertically by overflow:hidden and unreadable sub-11px body copy.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("p,li,dd,blockquote,h1,h2,h3,h4,h5,h6")) {
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el) || (el.textContent || "").trim().length < 15) continue;
                    const cs = getComputedStyle(el);
                    const fs = parseFloat(cs.fontSize) || 16;
                    if (fs < 10.5) {
                        domNodes.push(el);
                        if (issues.length < 15) issues.push(H.selectorHint(el) + " font-size " + fs.toFixed(1) + "px (< 11px)");
                    }
                    if ((cs.overflowY === "hidden" || cs.overflow === "hidden") && el.scrollHeight > el.clientHeight + 3 && el.clientHeight > 0) {
                        domNodes.push(el);
                        if (issues.length < 15) {
                            issues.push(H.selectorHint(el) + " clips text vertically (" + el.scrollHeight + " > " + el.clientHeight + ")");
                        }
                    }
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes: domNodes.slice(0, 20), issues };
            }
        },
        {
            name: "wcagAAAEnhancedContrastMetrics",
            description: "WCAG 2.1 SC 1.4.6 (AAA Enhanced Contrast, >= 7:1 normal / >= 4.5:1 large): measures primary body prose contrast and reports lowest observed ratio.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                let minRatio = 99;
                let belowAAA = 0;
                let checked = 0;
                for (const el of document.querySelectorAll("main p,main h1,main h2,main h3,article p")) {
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el) || (el.textContent || "").trim().length < 4) continue;
                    const cs = getComputedStyle(el);
                    const fg = H.parseColor(cs.color);
                    const bg = H.effectiveBackground(el);
                    if (!fg || !bg) continue;
                    checked++;
                    const fs = parseFloat(cs.fontSize) || 16;
                    const fw = parseInt(cs.fontWeight, 10) || 400;
                    const target = fs >= 24 || (fs >= 18.66 && fw >= 700) ? 4.5 : 7.0;
                    const ratio = H.contrastRatio(fg, bg);
                    if (ratio < minRatio) minRatio = ratio;
                    if (ratio + 0.05 < target) belowAAA++;
                }
                return {
                    level: "pass",
                    checkedPrimaryText: checked,
                    minObservedRatio: checked ? Number(minRatio.toFixed(2)) : null,
                    elementsBelowAAA: belowAAA,
                    meetsAAA: checked > 0 && belowAAA === 0
                };
            }
        },
        {
            name: "uniqueLandmarkNamesWCAG131",
            description: "WCAG 1.3.1: when multiple landmarks of the same role appear on a page, each must have a unique accessible name (Esperluette: a11y.uniqueLandmarkNames).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const role of ["navigation", "complementary", "region", "search"]) {
                    const els = H.getElementsByRole(role).filter((el) => !H.isHiddenFromAT(el));
                    if (els.length <= 1) continue;
                    const seen = new Set<string>();
                    for (const el of els) {
                        const name =
                            (el.getAttribute("aria-label") || "").trim() ||
                            (el.hasAttribute("aria-labelledby") ? H.accessibleName(el) : "");
                        if (!name) {
                            domNodes.push(el);
                            issues.push("Multiple '" + role + "' landmarks (" + els.length + ") but instance lacks aria-label/aria-labelledby");
                        } else {
                            const key = name.toLowerCase();
                            if (seen.has(key)) {
                                domNodes.push(el);
                                issues.push("Duplicate '" + role + "' landmark name: '" + name + "'");
                            } else {
                                seen.add(key);
                            }
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["aria-label", "aria-labelledby", "role"],
                    issues
                };
            }
        },
        {
            name: "identicalLinksSamePurposeWCAG244",
            description: "WCAG 2.4.4 / 2.4.9: ensure visible links with identical accessible names point to the same destination (Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const byName = new Map<string, string>();
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const a of document.querySelectorAll("a[href]")) {
                    if (H.isHiddenFromAT(a)) continue;
                    const name = H.accessibleName(a).toLowerCase().replace(/\s+/g, " ").trim();
                    if (!name) continue;
                    let dest = a.getAttribute("href") || "";
                    try {
                        dest = new URL(dest, location.href).href;
                    } catch {
                        // Keep raw href if non-standard
                    }
                    const prev = byName.get(name);
                    if (!prev) byName.set(name, dest);
                    else if (prev !== dest) {
                        domNodes.push(a);
                        issues.push("Identical link name '" + name + "' points to different URLs (" + prev + " vs " + dest + ")");
                    }
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes, domAttributes: ["href", "aria-label"], issues };
            }
        },
        {
            name: "ariaRequiredAttributesPresent",
            description: "WAI-ARIA 1.2 & Lighthouse aria-required-attr: ensure explicit ARIA roles declare all mandatory state/property attributes.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const reqs: Readonly<Record<string, readonly string[]>> = {
                    checkbox: ["aria-checked"],
                    switch: ["aria-checked"],
                    menuitemcheckbox: ["aria-checked"],
                    menuitemradio: ["aria-checked"],
                    slider: ["aria-valuenow"],
                    spinbutton: ["aria-valuenow"],
                    scrollbar: ["aria-controls", "aria-valuenow"],
                    combobox: ["aria-expanded"],
                    heading: ["aria-level"],
                    option: ["aria-selected"]
                };
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("[role]")) {
                    if (H.isHiddenFromAT(el)) continue;
                    const role = (el.getAttribute("role") || "").trim().toLowerCase().split(/\s+/)[0];
                    const needed = reqs[role];
                    if (!needed) continue;
                    if (role === "checkbox" && el.tagName === "INPUT" && (el as HTMLInputElement).type === "checkbox") continue;
                    if (role === "slider" && el.tagName === "INPUT" && (el as HTMLInputElement).type === "range") continue;
                    if (role === "heading" && /^H[1-6]$/.test(el.tagName)) continue;
                    if (role === "option" && el.tagName === "OPTION") continue;
                    for (const attr of needed) {
                        if (!el.hasAttribute(attr)) {
                            domNodes.push(el);
                            issues.push("role='" + role + "' missing required attribute " + attr);
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["role", "aria-checked", "aria-valuenow", "aria-expanded", "aria-level", "aria-selected"],
                    issues
                };
            }
        },
        {
            name: "ariaAllowedAttributesForRole",
            description: "WAI-ARIA 1.2 & Lighthouse aria-allowed-attr: ensure role-specific ARIA attributes only appear on permitted roles.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const allowed: Readonly<Record<string, ReadonlySet<string>>> = {
                    "aria-checked": new Set(["checkbox", "menuitemcheckbox", "menuitemradio", "option", "radio", "switch", "treeitem"]),
                    "aria-selected": new Set(["gridcell", "option", "row", "tab", "columnheader", "rowheader", "treeitem"]),
                    "aria-pressed": new Set(["button"]),
                    "aria-level": new Set(["heading", "listitem", "row", "treeitem", "comment"]),
                    "aria-placeholder": new Set(["textbox", "searchbox", "combobox", "spinbutton"]),
                    "aria-valuenow": new Set(["meter", "progressbar", "scrollbar", "separator", "slider", "spinbutton"])
                };
                const attrs = Object.keys(allowed);
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll(attrs.map((a) => "[" + a + "]").join(","))) {
                    const role = H.computeRole(el) || "generic";
                    for (const attr of attrs) {
                        if (el.hasAttribute(attr) && !allowed[attr].has(role)) {
                            domNodes.push(el);
                            issues.push(attr + " not permitted on role='" + role + "' (<" + el.tagName.toLowerCase() + ">)");
                        }
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: attrs, issues };
            }
        },
        {
            name: "interactiveElementsKeyboardReachable",
            description: "WCAG 2.1.1 (Keyboard): ensure non-native elements with interactive ARIA roles declare tabindex.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const interactive = new Set([
                    "button", "link", "tab", "checkbox", "switch", "radio",
                    "menuitem", "menuitemcheckbox", "menuitemradio", "slider", "textbox", "combobox"
                ]);
                const nativeFocusable = new Set(["A", "BUTTON", "INPUT", "SELECT", "TEXTAREA", "SUMMARY"]);
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("[role]")) {
                    if (H.isHiddenFromAT(el) || el.getAttribute("aria-disabled") === "true") continue;
                    const role = (el.getAttribute("role") || "").trim().toLowerCase().split(/\s+/)[0];
                    if (interactive.has(role) && !nativeFocusable.has(el.tagName) && !el.hasAttribute("tabindex")) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + " role='" + role + "'> lacks tabindex for keyboard access");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["role", "tabindex"], issues };
            }
        },
        {
            name: "formGroupingAndErrorSemanticsWCAG331",
            description: "WCAG 3.3.1 / 3.3.2: ensure <fieldset> has a <legend> and [aria-invalid='true'] controls link to an error message.",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const fs of document.querySelectorAll("fieldset")) {
                    if (H.isHiddenFromAT(fs)) continue;
                    const leg = fs.querySelector(":scope > legend");
                    if (!leg || !(leg.textContent || "").trim()) {
                        domNodes.push(fs);
                        issues.push("<fieldset> missing non-empty <legend>");
                    }
                }
                for (const el of document.querySelectorAll("[aria-invalid='true']")) {
                    if (!H.isHiddenFromAT(el) && !el.getAttribute("aria-errormessage") && !el.getAttribute("aria-describedby")) {
                        domNodes.push(el);
                        issues.push("[aria-invalid='true'] lacks aria-errormessage or aria-describedby");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["aria-invalid", "aria-errormessage", "aria-describedby"],
                    issues
                };
            }
        },
        {
            name: "autoplayMediaAndMotionSafetyWCAG142",
            description: "WCAG 1.4.2 / 2.2.2: ensure autoplaying <audio>/<video> elements are muted or expose controls, and flag unguarded infinite CSS animations.",
            supports: 1,
            test: async () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("audio[autoplay],video[autoplay]")) {
                    if (!(el as HTMLMediaElement).muted && !el.hasAttribute("controls")) {
                        domNodes.push(el);
                        issues.push("Autoplaying <" + el.tagName.toLowerCase() + "> is neither muted nor has controls");
                    }
                }
                const allCSS = await WebInspectorAudit.H.allCssText();
                if (/animation(?:-iteration-count)?\s*:[^;]*\binfinite\b/i.test(allCSS) && !/prefers-reduced-motion/i.test(allCSS)) {
                    issues.push("Infinite CSS animation found without prefers-reduced-motion override");
                }
                return {
                    level: domNodes.length ? "fail" : issues.length ? "warn" : "pass",
                    domNodes,
                    domAttributes: ["autoplay", "muted", "controls"],
                    issues
                };
            }
        }
    ]
};
