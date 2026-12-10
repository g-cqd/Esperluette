// Group 2: Accessibility (WCAG 2.1 / 2.2, WAI-ARIA 1.2, Apple Safari Accessibility.audit, Esperluette & Google Lighthouse axe-core)

export const accessibilityGroup = {
    name: "Accessibility (WCAG 2.1/2.2, WAI-ARIA & Safari + Lighthouse)",
    fileName: "Accessibility.audit",
    description: "Combines all Apple Safari Accessibility checks, Esperluette WCAG 2.5.3/4.1.2 gates, and Google Lighthouse / axe-core 4.14 accessibility audits.",
    supports: 1,
    tests: [
        {
            name: "ariaRequiredChildren",
            description: "Ensure composite WAI-ARIA container roles (menu, menubar, grid, rowgroup, table, listbox, tree, radiogroup, feed, tablist, row, list, combobox) contain their required owned elements (Safari Accessibility.audit + Lighthouse: aria-required-children).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var relationships = {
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
                var failNodes = [];
                var warnNodes = [];
                var details = [];
                function hasDescendantRole(node, expected) {
                    var c = node;
                    while (c) {
                        if (c.nodeType === 1 && !H.isHiddenFromAT(c)) {
                            var r = H.getAXProps(c).role;
                            if (r && expected.indexOf(r) !== -1) return true;
                            if (c.firstChild && hasDescendantRole(c.firstChild, expected)) return true;
                        }
                        c = c.nextSibling;
                    }
                    return false;
                }
                var roles = Object.keys(relationships);
                for (var i = 0; i < roles.length; i++) {
                    var role = roles[i];
                    var expected = relationships[role];
                    var parents = H.getElementsByRole(role);
                    for (var j = 0; j < parents.length; j++) {
                        var parent = parents[j];
                        if (H.isHiddenFromAT(parent)) continue;
                        if (role === "combobox" && (parent.tagName === "INPUT" || parent.tagName === "SELECT")) continue;
                        if (!hasDescendantRole(parent.firstChild, expected)) {
                            if (role === "list") warnNodes.push(parent);
                            else failNodes.push(parent);
                            details.push("role=\"" + role + "\" missing required child (" + expected.join("|") + ")");
                        }
                    }
                }
                var domNodes = failNodes.concat(warnNodes);
                return {
                    level: failNodes.length ? "fail" : (warnNodes.length ? "warn" : "pass"),
                    domNodes: domNodes,
                    domAttributes: ["role"],
                    issues: details
                };
            }
        },
        {
            name: "ariaRequiredParent",
            description: "Ensure child ARIA roles (listitem, menuitem, option, tab, row, cell, gridcell, treeitem) are contained inside their required parent role (Lighthouse: aria-required-parent).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var requiredParents = {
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
                var domNodes = [];
                var issues = [];
                var childRoles = Object.keys(requiredParents);
                for (var i = 0; i < childRoles.length; i++) {
                    var role = childRoles[i];
                    var parents = requiredParents[role];
                    var els = H.getElementsByRole(role);
                    for (var j = 0; j < els.length; j++) {
                        var el = els[j];
                        if (H.isHiddenFromAT(el)) continue;
                        var cur = el.parentElement;
                        var found = false;
                        while (cur) {
                            var pr = H.getAXProps(cur).role;
                            if (pr && parents.indexOf(pr) !== -1) { found = true; break; }
                            cur = cur.parentElement;
                        }
                        if (!found) {
                            domNodes.push(el);
                            issues.push("role=\"" + role + "\" missing required parent (" + parents.join("|") + ")");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["role"],
                    issues: issues
                };
            }
        },
        {
            name: "ariaValidRolesAndAttributes",
            description: "Ensure WAI-ARIA roles are valid and non-deprecated, aria-labelledby is spelled correctly, and aria-* attributes/values are valid (Safari: testForAriaLabelledBySpelling, Esperluette: w3c.invalid-role, Lighthouse: aria-roles, aria-deprecated-role, aria-valid-attr, aria-valid-attr-value).",
            supports: 1,
            test: function () {
                var validRoles = new Set("alert alertdialog application article banner blockquote button caption cell checkbox code columnheader combobox complementary contentinfo definition deletion dialog document emphasis feed figure form generic grid gridcell group heading img insertion link list listbox listitem log main marquee math menu menubar menuitem menuitemcheckbox menuitemradio meter navigation none note option paragraph presentation progressbar radio radiogroup region row rowgroup rowheader scrollbar search searchbox separator slider spinbutton status strong subscript superscript switch tab table tablist tabpanel term textbox time timer toolbar tooltip tree treegrid treeitem".split(" "));
                var deprecatedRoles = new Set(["directory"]);
                var validAria = new Set("aria-activedescendant aria-atomic aria-autocomplete aria-braillelabel aria-brailleroledescription aria-busy aria-checked aria-colcount aria-colindex aria-colindextext aria-colspan aria-controls aria-current aria-describedby aria-description aria-details aria-disabled aria-dropeffect aria-errormessage aria-expanded aria-flowto aria-grabbed aria-haspopup aria-hidden aria-invalid aria-keyshortcuts aria-label aria-labelledby aria-level aria-live aria-modal aria-multiline aria-multiselectable aria-orientation aria-owns aria-placeholder aria-posinset aria-pressed aria-readonly aria-relevant aria-required aria-roledescription aria-rowcount aria-rowindex aria-rowindextext aria-rowspan aria-selected aria-setsize aria-sort aria-valuemax aria-valuemin aria-valuenow aria-valuetext".split(" "));
                var boolAttrs = new Set(["aria-atomic", "aria-busy", "aria-disabled", "aria-hidden", "aria-modal", "aria-multiline", "aria-multiselectable", "aria-readonly", "aria-required"]);
                var domNodes = [];
                var issues = [];
                var all = document.querySelectorAll("*");
                for (var i = 0; i < all.length; i++) {
                    var el = all[i];
                    var bad = false;
                    var roleAttr = el.getAttribute("role");
                    if (roleAttr !== null) {
                        var tokens = roleAttr.trim().toLowerCase().split(/\s+/).filter(Boolean);
                        if (!tokens.length) {
                            bad = true;
                            issues.push("Empty role attribute");
                        }
                        for (var t = 0; t < tokens.length; t++) {
                            if (deprecatedRoles.has(tokens[t])) {
                                bad = true;
                                issues.push("Deprecated ARIA role: " + tokens[t]);
                            } else if (!validRoles.has(tokens[t])) {
                                bad = true;
                                issues.push("Invalid ARIA role: " + tokens[t]);
                            }
                        }
                    }
                    for (var a = 0; a < el.attributes.length; a++) {
                        var name = el.attributes[a].name.toLowerCase();
                        var val = el.attributes[a].value.trim();
                        if (name === "aria-labeledby") {
                            bad = true;
                            issues.push("Misspelled aria-labeledby (use aria-labelledby)");
                        } else if (name.indexOf("aria-") === 0) {
                            if (!validAria.has(name)) {
                                bad = true;
                                issues.push("Unknown ARIA attribute: " + name);
                            } else if (boolAttrs.has(name) && val !== "true" && val !== "false") {
                                bad = true;
                                issues.push("Invalid boolean value " + name + "=\"" + val + "\"");
                            }
                        }
                    }
                    if (bad) domNodes.push(el);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["role", "aria-labeledby", "aria-labelledby", "aria-hidden"],
                    issues: issues
                };
            }
        },
        {
            name: "ariaNamingProhibitedAndPresentationConflict",
            description: "Ensure aria-label/aria-labelledby are not placed on naming-prohibited generic elements and role=none/presentation elements have no conflicting ARIA attributes or focusability (Esperluette: w3c.aria-naming-prohibited, Lighthouse: aria-prohibited-attr, presentation-role-conflict).",
            supports: 1,
            test: function () {
                var prohibitedTags = new Set("span div p strong em code sub sup del ins b i s small u caption".split(" "));
                var prohibitedRoles = new Set("caption code deletion emphasis generic insertion none paragraph presentation strong subscript superscript".split(" "));
                var domNodes = [];
                var issues = [];
                var els = document.querySelectorAll("[aria-label], [aria-labelledby], [role=\"none\"], [role=\"presentation\"]");
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    var tag = el.tagName.toLowerCase();
                    var role = (el.getAttribute("role") || "").trim().toLowerCase();
                    var hasNaming = el.hasAttribute("aria-label") || el.hasAttribute("aria-labelledby");
                    if (hasNaming && ((role && prohibitedRoles.has(role)) || (!role && prohibitedTags.has(tag)))) {
                        domNodes.push(el);
                        issues.push("Naming prohibited on <" + tag + (role ? " role=\"" + role + "\"" : "") + ">");
                    }
                    if (role === "none" || role === "presentation") {
                        var tab = el.getAttribute("tabindex");
                        if (tab !== null && parseInt(tab, 10) >= 0) {
                            domNodes.push(el);
                            issues.push("role=\"" + role + "\" conflict: element is focusable (tabindex=" + tab + ")");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["role", "aria-label", "aria-labelledby", "tabindex"],
                    issues: issues
                };
            }
        },
        {
            name: "ariaHiddenUsage",
            description: "Ensure aria-hidden values are valid, body is not aria-hidden=\"true\", no focusable element is inside aria-hidden=\"true\", and warn on aria-hidden=\"false\" (Safari: testForInvalidAriaHiddenValue, testForAriaHiddenFalse, Esperluette: w3c.aria-hidden-focusable, Lighthouse: aria-hidden-body, aria-hidden-focus).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var fails = [];
                var warns = [];
                var issues = [];
                var invalid = document.querySelectorAll("[aria-hidden]:not([aria-hidden=\"true\"]):not([aria-hidden=\"false\"])");
                for (var i = 0; i < invalid.length; i++) {
                    fails.push(invalid[i]);
                    issues.push("Invalid aria-hidden value: \"" + invalid[i].getAttribute("aria-hidden") + "\"");
                }
                if (document.body && document.body.getAttribute("aria-hidden") === "true") {
                    fails.push(document.body);
                    issues.push("<body> has aria-hidden=\"true\"");
                }
                var hiddenTrees = document.querySelectorAll("[aria-hidden=\"true\"]");
                for (var j = 0; j < hiddenTrees.length; j++) {
                    var tree = hiddenTrees[j];
                    if (H.isHiddenByCSS(tree)) continue;
                    var focusables = tree.matches("a[href],button,input:not([type=hidden]),select,textarea,[tabindex]") ? [tree] : [];
                    focusables = focusables.concat(Array.from(tree.querySelectorAll("a[href],button,input:not([type=hidden]),select,textarea,[tabindex]")));
                    for (var k = 0; k < focusables.length; k++) {
                        var f = focusables[k];
                        if (H.isHiddenByCSS(f) || f.disabled) continue;
                        var ti = f.getAttribute("tabindex");
                        if (ti !== null && parseInt(ti, 10) < 0) continue;
                        fails.push(f);
                        issues.push("Focusable <" + f.tagName.toLowerCase() + "> inside aria-hidden=\"true\"");
                    }
                }
                var falses = Array.from(document.querySelectorAll("[aria-hidden=\"false\"]"));
                for (var m = 0; m < falses.length; m++) {
                    warns.push(falses[m]);
                    issues.push("Avoid aria-hidden=\"false\" (redundant/inconsistent)");
                }
                return {
                    level: fails.length ? "fail" : (warns.length ? "warn" : "pass"),
                    domNodes: fails.concat(warns),
                    domAttributes: ["aria-hidden", "tabindex"],
                    issues: issues
                };
            }
        },
        {
            name: "landmarksBannersAndSkipLink",
            description: "Ensure the document has one <main> landmark, at most one banner landmark, and a focusable skip link or bypass landmark (Safari: testForMultipleBanners, testForMultipleMainContentSections, Lighthouse: landmark-one-main, skip-link, bypass).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var mains = H.getElementsByRole("main").filter(function (el) { return !H.isHiddenFromAT(el); });
                var banners = H.getElementsByRole("banner").filter(function (el) { return !H.isHiddenFromAT(el); });
                var domNodes = [];
                var issues = [];
                var hasFail = false;
                if (mains.length === 0) {
                    hasFail = true;
                    issues.push("Missing <main> / role=\"main\" landmark");
                } else if (mains.length > 1) {
                    hasFail = true;
                    domNodes = domNodes.concat(mains);
                    issues.push("Multiple main landmarks (" + mains.length + ")");
                }
                if (banners.length > 1) {
                    hasFail = true;
                    domNodes = domNodes.concat(banners);
                    issues.push("Multiple banner landmarks (" + banners.length + ")");
                }
                var firstLink = document.querySelector("a[href^=\"#\"]");
                var skipOk = false;
                if (firstLink) {
                    var targetId = firstLink.getAttribute("href").slice(1);
                    if (targetId && document.getElementById(targetId)) skipOk = true;
                }
                if (!skipOk && !mains.length) {
                    issues.push("No valid skip link targeting an existing landmark ID");
                }
                return {
                    level: hasFail ? "fail" : (skipOk ? "pass" : "warn"),
                    domNodes: domNodes,
                    domAttributes: ["role", "href", "id"],
                    mainCount: mains.length,
                    bannerCount: banners.length,
                    hasValidSkipLink: skipOk,
                    issues: issues
                };
            }
        },
        {
            name: "multipleLiveRegions",
            description: "Warn when multiple ARIA live regions exist on the page (Safari: testForMultipleLiveRegions).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var liveRoles = ["alert", "log", "status", "marquee", "timer"];
                var set = new Set();
                for (var i = 0; i < liveRoles.length; i++) {
                    var els = H.getElementsByRole(liveRoles[i]);
                    for (var j = 0; j < els.length; j++) set.add(els[j]);
                }
                var liveAttrs = document.querySelectorAll("[aria-live=\"polite\"], [aria-live=\"assertive\"]");
                for (var k = 0; k < liveAttrs.length; k++) set.add(liveAttrs[k]);
                var domNodes = Array.from(set);
                return {
                    level: domNodes.length > 1 ? "warn" : "pass",
                    domNodes: domNodes.length > 1 ? domNodes : [],
                    domAttributes: ["aria-live", "role"]
                };
            }
        },
        {
            name: "headingHierarchyAndSingleH1",
            description: "Ensure exactly one <h1> exists, no heading is empty, and heading levels do not skip (Esperluette: a11y.h1Count, a11y.headingOrder, Lighthouse: heading-order, empty-heading).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var headings = Array.from(document.querySelectorAll("h1,h2,h3,h4,h5,h6,[role=\"heading\"]")).filter(function (el) {
                    return !H.isHiddenFromAT(el);
                });
                var h1s = [];
                var failNodes = [];
                var warnNodes = [];
                var issues = [];
                var lastLevel = 0;
                for (var i = 0; i < headings.length; i++) {
                    var el = headings[i];
                    var level = /^H([1-6])$/.test(el.tagName) ? parseInt(el.tagName.slice(1), 10) : parseInt(el.getAttribute("aria-level") || "2", 10);
                    if (level === 1) h1s.push(el);
                    var name = H.accessibleName(el);
                    if (!name) {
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
                    failNodes = failNodes.concat(h1s);
                    issues.push("Expected exactly 1 <h1>, found " + h1s.length);
                }
                return {
                    level: failNodes.length ? "fail" : (warnNodes.length ? "warn" : "pass"),
                    domNodes: failNodes.concat(warnNodes),
                    h1Count: h1s.length,
                    totalHeadings: headings.length,
                    issues: issues
                };
            }
        },
        {
            name: "accessibleLinkNames",
            description: "Ensure every visible link has a discernible accessible name (Safari: testForLinkLabels, Lighthouse: link-name).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var links = H.getElementsByRole("link");
                var domNodes = links.filter(function (link) {
                    var p = H.getAXProps(link);
                    return !p.hidden && !(p.label && p.label.trim());
                });
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["href", "aria-label", "aria-labelledby", "title"]
                };
            }
        },
        {
            name: "accessibleButtonDialogAndWidgetNames",
            description: "Ensure buttons, dialogs, menu items, toggle fields, meters, progressbars, tooltips, and treeitems have accessible names (Safari: testButtonLabels, testDialogsForLabels, Lighthouse: button-name, input-button-name, aria-command-name, aria-dialog-name, aria-toggle-field-name, aria-meter-name, aria-progressbar-name, aria-tooltip-name, aria-treeitem-name).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var roles = ["button", "dialog", "alertdialog", "menuitem", "menuitemcheckbox", "menuitemradio", "checkbox", "switch", "radio", "meter", "progressbar", "tooltip", "treeitem"];
                var domNodes = [];
                var issues = [];
                var seen = new Set();
                for (var i = 0; i < roles.length; i++) {
                    var els = H.getElementsByRole(roles[i]);
                    for (var j = 0; j < els.length; j++) {
                        var el = els[j];
                        if (seen.has(el) || H.isHiddenFromAT(el)) continue;
                        seen.add(el);
                        var p = H.getAXProps(el);
                        if (!p.hidden && !(p.label && p.label.trim())) {
                            domNodes.push(el);
                            issues.push("role=\"" + roles[i] + "\" (<" + el.tagName.toLowerCase() + ">) missing accessible name");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["aria-label", "aria-labelledby", "title", "role"],
                    issues: issues
                };
            }
        },
        {
            name: "accessibleImagesAndMediaAlt",
            description: "Ensure <img>, role=\"img\", <input type=image>, <object>, <svg role=img> have alt/accessible names, no redundant alt duplicating adjacent link text, and <video> has caption tracks (Safari: testImageLabels, Esperluette: a11y.imgAlt, Lighthouse: image-alt, image-redundant-alt, input-image-alt, object-alt, svg-img-alt, video-caption).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var imgs = document.querySelectorAll("img");
                for (var i = 0; i < imgs.length; i++) {
                    var img = imgs[i];
                    if (H.isHiddenFromAT(img)) continue;
                    var alt = img.getAttribute("alt");
                    if (alt === null) {
                        domNodes.push(img);
                        issues.push("<img> missing alt attribute");
                    } else if (alt.trim()) {
                        var link = img.closest("a");
                        if (link) {
                            var linkText = H.visibleText(link).replace(alt.trim(), "").trim();
                            if (linkText && linkText.toLowerCase() === alt.trim().toLowerCase()) {
                                domNodes.push(img);
                                issues.push("Redundant img alt duplicates adjacent link text: \"" + alt.trim() + "\"");
                            }
                        }
                    }
                }
                var roleImgs = document.querySelectorAll("[role=\"img\"]");
                for (var r = 0; r < roleImgs.length; r++) {
                    if (H.isHiddenFromAT(roleImgs[r])) continue;
                    if (!H.accessibleName(roleImgs[r])) {
                        domNodes.push(roleImgs[r]);
                        issues.push("Element with role=\"img\" missing accessible name");
                    }
                }
                var inputImgs = document.querySelectorAll("input[type=\"image\"]");
                for (var k = 0; k < inputImgs.length; k++) {
                    if (!H.accessibleName(inputImgs[k])) {
                        domNodes.push(inputImgs[k]);
                        issues.push("<input type=\"image\"> missing alt text");
                    }
                }
                var objs = document.querySelectorAll("object");
                for (var o = 0; o < objs.length; o++) {
                    if (!H.accessibleName(objs[o])) {
                        domNodes.push(objs[o]);
                        issues.push("<object> missing accessible text");
                    }
                }
                var videos = document.querySelectorAll("video");
                for (var v = 0; v < videos.length; v++) {
                    if (videos[v].muted && videos[v].autoplay && videos[v].loop) continue;
                    if (!videos[v].querySelector("track[kind=\"captions\"]")) {
                        domNodes.push(videos[v]);
                        issues.push("<video> missing <track kind=\"captions\">");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["alt", "aria-label", "aria-labelledby", "role"],
                    issues: issues
                };
            }
        },
        {
            name: "formControlLabelsAndVisibility",
            description: "Ensure every accessible form control (<input>, <select>, <textarea>) has a visible associated <label> (catching hidden labels for active sr-only inputs!), no conflicting multiple labels, and valid autocomplete tokens (Esperluette: a11y.inputLabel, Lighthouse: label, select-name, form-field-multiple-labels, autocomplete-valid).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var exempt = new Set(["hidden", "submit", "reset", "button", "image"]);
                var validAutocomplete = new Set("off on name honorific-prefix given-name additional-name family-name honorific-suffix nickname email username new-password current-password one-time-code organization-title organization street-address address-line1 address-line2 address-line3 address-level4 address-level3 address-level2 address-level1 country country-name postal-code cc-name cc-given-name cc-additional-name cc-family-name cc-number cc-exp cc-exp-month cc-exp-year cc-csc cc-type transaction-currency transaction-amount language bday bday-day bday-month bday-year sex tel tel-country-code tel-national tel-area-code tel-local tel-extension impp url photo webauthn".split(" "));
                var domNodes = [];
                var issues = [];
                var controls = document.querySelectorAll("input, select, textarea");
                for (var i = 0; i < controls.length; i++) {
                    var el = controls[i];
                    if (el.tagName === "INPUT" && exempt.has((el.getAttribute("type") || "text").toLowerCase())) continue;
                    if (H.isHiddenFromAT(el)) continue;
                    var hasAria = !!((el.getAttribute("aria-label") || "").trim() || (el.getAttribute("aria-labelledby") || "").trim());
                    var assocLabels = [];
                    var hiddenLabels = [];
                    if (el.id) {
                        var allLabels = document.querySelectorAll("label[for]");
                        for (var j = 0; j < allLabels.length; j++) {
                            if (allLabels[j].getAttribute("for") === el.id) {
                                if (H.isHiddenByCSS(allLabels[j])) hiddenLabels.push(allLabels[j]);
                                else assocLabels.push(allLabels[j]);
                            }
                        }
                    }
                    var wrapping = el.closest("label");
                    if (wrapping && assocLabels.indexOf(wrapping) === -1) {
                        if (H.isHiddenByCSS(wrapping)) hiddenLabels.push(wrapping);
                        else assocLabels.push(wrapping);
                    }
                    if (!hasAria && assocLabels.length === 0) {
                        domNodes.push(el);
                        if (hiddenLabels.length > 0) {
                            issues.push(H.selectorHint(el) + " has only hidden <label> while input remains in accessibility tree");
                        } else {
                            issues.push(H.selectorHint(el) + " has no associated <label> or aria-label");
                        }
                    }
                    if (assocLabels.length > 1) {
                        domNodes.push(el);
                        issues.push(H.selectorHint(el) + " has " + assocLabels.length + " visible <label> elements");
                    }
                    var ac = (el.getAttribute("autocomplete") || "").trim();
                    if (ac) {
                        var parts = ac.toLowerCase().split(/\s+/);
                        var last = parts[parts.length - 1];
                        if (!validAutocomplete.has(last)) {
                            domNodes.push(el);
                            issues.push("Invalid autocomplete token: \"" + ac + "\"");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["id", "for", "aria-label", "aria-labelledby", "autocomplete"],
                    issues: issues
                };
            }
        },
        {
            name: "labelContentNameMismatch",
            description: "WCAG 2.5.3 (Label in Name): Ensure interactive controls (<a>, <button>, role=link/button) with explicit aria-label contain their visible alphanumeric text verbatim (Esperluette: a11y.labelInName, Lighthouse: label-content-name-mismatch).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var els = document.querySelectorAll("a[aria-label], button[aria-label], [role=\"link\"][aria-label], [role=\"button\"][aria-label]");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    if (H.isHiddenFromAT(el)) continue;
                    var rawAria = (el.getAttribute("aria-label") || "").trim();
                    var ariaNorm = H.normalizeAlphaNum(rawAria);
                    var visNorm = H.normalizeAlphaNum(H.visibleText(el));
                    if (!visNorm || !ariaNorm) continue;
                    if (ariaNorm.indexOf(visNorm) === -1) {
                        domNodes.push(el);
                        issues.push("aria-label \"" + rawAria + "\" does not contain visible text \"" + visNorm + "\"");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["aria-label"],
                    issues: issues
                };
            }
        },
        {
            name: "colorContrastWCAG",
            description: "Verify visible text foreground against composited background color meets WCAG 2.1 AA contrast (>= 4.5:1 normal text, >= 3.0:1 large/bold text) (Esperluette: contrast.wcag, AemiCSS: css.lowContrast, Lighthouse: color-contrast).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var checked = 0;
                var walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
                var visited = new Set();
                var textNode;
                while ((textNode = walker.nextNode())) {
                    if (!textNode.nodeValue || !textNode.nodeValue.trim()) continue;
                    var el = textNode.parentElement;
                    if (!el || visited.has(el)) continue;
                    visited.add(el);
                    if (el.tagName === "SCRIPT" || el.tagName === "STYLE" || el.tagName === "NOSCRIPT") continue;
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el)) continue;
                    var cs = getComputedStyle(el);
                    if (parseFloat(cs.opacity) < 0.05) continue;
                    var fg = H.parseColor(cs.color);
                    var bg = H.effectiveBackground(el);
                    if (!fg || !bg) continue;
                    checked++;
                    var fontSize = parseFloat(cs.fontSize) || 16;
                    var fontWeight = parseInt(cs.fontWeight, 10) || 400;
                    var isLarge = fontSize >= 24 || (fontSize >= 18.66 && fontWeight >= 700);
                    var minRatio = isLarge ? 3.0 : 4.5;
                    var ratio = H.contrastRatio(fg, bg);
                    if (ratio + 0.05 < minRatio) {
                        domNodes.push(el);
                        if (issues.length < 25) {
                            issues.push(H.selectorHint(el) + " ratio " + ratio.toFixed(2) + ":1 < " + minRatio + ":1 (\"" + textNode.nodeValue.trim().slice(0, 32) + "\")");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes.slice(0, 30),
                    checkedElements: checked,
                    failingCount: domNodes.length,
                    issues: issues
                };
            }
        },
        {
            name: "linkDistinguishableInText",
            description: "Ensure links embedded in prose blocks are distinguishable without relying solely on color (underline, border, decoration, or >= 3:1 contrast vs surrounding text) (Lighthouse: link-in-text-block).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var links = document.querySelectorAll("p a[href], blockquote a[href], li a[href]");
                var domNodes = [];
                for (var i = 0; i < links.length; i++) {
                    var a = links[i];
                    if (!H.isVisuallyRendered(a) || a.closest("nav,header,footer")) continue;
                    var p = a.parentElement;
                    if (!p) continue;
                    // Only treat as inline prose link if parent contains direct non-whitespace text nodes
                    var directText = "";
                    for (var n = p.firstChild; n; n = n.nextSibling) {
                        if (n.nodeType === 3) directText += n.nodeValue || "";
                    }
                    if (directText.trim().length < 8) continue;
                    var acs = getComputedStyle(a);
                    var pcs = getComputedStyle(p);
                    var hasDecor = acs.textDecorationLine && acs.textDecorationLine !== "none";
                    var hasBorder = parseFloat(acs.borderBottomWidth) > 0;
                    var boldDiff = (parseInt(acs.fontWeight, 10) || 400) >= (parseInt(pcs.fontWeight, 10) || 400) + 200;
                    if (hasDecor || hasBorder || boldDiff) continue;
                    var c1 = H.parseColor(acs.color);
                    var c2 = H.parseColor(pcs.color);
                    if (c1 && c2 && H.contrastRatio(c1, c2) >= 3.0) continue;
                    domNodes.push(a);
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["href"]
                };
            }
        },
        {
            name: "keyboardFocusTabindexAndAccesskeys",
            description: "Ensure no element uses tabindex > 0 and all accesskey values are unique (Lighthouse: tabindex, accesskeys).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var tabs = document.querySelectorAll("[tabindex]");
                for (var i = 0; i < tabs.length; i++) {
                    var v = parseInt(tabs[i].getAttribute("tabindex"), 10);
                    if (!isNaN(v) && v > 0) {
                        domNodes.push(tabs[i]);
                        issues.push("Positive tabindex=\"" + v + "\" disrupts natural focus order");
                    }
                }
                var aks = document.querySelectorAll("[accesskey]");
                var seen = new Set();
                for (var j = 0; j < aks.length; j++) {
                    var k = (aks[j].getAttribute("accesskey") || "").trim().toLowerCase();
                    if (k && seen.has(k)) {
                        domNodes.push(aks[j]);
                        issues.push("Duplicate accesskey=\"" + k + "\"");
                    }
                    if (k) seen.add(k);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["tabindex", "accesskey"],
                    issues: issues
                };
            }
        },
        {
            name: "touchTargetSize",
            description: "Verify interactive targets meet WCAG 2.2 SC 2.5.8 minimum 24x24 CSS px size or satisfy the 24px spacing exception without crowding adjacent targets (Lighthouse: target-size).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var raw = document.querySelectorAll("a[href], button, input:not([type=hidden]), select, summary, [role=\"button\"], [role=\"link\"], [role=\"tab\"]");
                var boxes = [];
                for (var i = 0; i < raw.length; i++) {
                    var el = raw[i];
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el)) continue;
                    var cs = getComputedStyle(el);
                    if (cs.display === "inline") continue;
                    var r = el.getBoundingClientRect();
                    if (r.width <= 0 || r.height <= 0) continue;
                    boxes.push({ el: el, r: r, cx: r.left + r.width / 2, cy: r.top + r.height / 2 });
                }
                var domNodes = [];
                var issues = [];
                for (var a = 0; a < boxes.length; a++) {
                    var item = boxes[a];
                    if (item.r.width >= 23.5 && item.r.height >= 23.5) continue;
                    // WCAG 2.2 SC 2.5.8 spacing exception: a 24px diameter circle (r=12) centered on target
                    // must not intersect any other target bounding box.
                    var crowded = false;
                    for (var b = 0; b < boxes.length; b++) {
                        if (a === b) continue;
                        var o = boxes[b].r;
                        var nx = Math.max(o.left, Math.min(item.cx, o.right));
                        var ny = Math.max(o.top, Math.min(item.cy, o.bottom));
                        var dx = item.cx - nx;
                        var dy = item.cy - ny;
                        if (dx * dx + dy * dy < 144) { crowded = true; break; }
                    }
                    if (crowded) {
                        domNodes.push(item.el);
                        if (issues.length < 20) {
                            issues.push(H.selectorHint(item.el) + " is " + Math.round(item.r.width) + "x" + Math.round(item.r.height) + "px and crowded (< 24px clearance)");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes.slice(0, 25),
                    issues: issues
                };
            }
        },
        {
            name: "viewportZoomAllowed",
            description: "Ensure <meta name=\"viewport\"> does not set user-scalable=no or maximum-scale < 5 (Lighthouse: meta-viewport).",
            supports: 1,
            test: function () {
                var meta = document.querySelector("meta[name=\"viewport\"]");
                if (!meta) return { level: "warn", issues: ["Missing <meta name=\"viewport\">"] };
                var content = (meta.getAttribute("content") || "").toLowerCase();
                var issues = [];
                if (/user-scalable\s*=\s*(no|0)/.test(content)) issues.push("user-scalable=no blocks pinch-to-zoom");
                var m = content.match(/maximum-scale\s*=\s*([\d.]+)/);
                if (m && parseFloat(m[1]) < 5) issues.push("maximum-scale=" + m[1] + " (< 5) restricts zoom");
                return {
                    level: issues.length ? "fail" : "pass",
                    domNodes: issues.length ? [meta] : [],
                    domAttributes: ["content"],
                    content: content,
                    issues: issues
                };
            }
        },
        {
            name: "tablesAndFramesAccessibility",
            description: "Ensure <iframe>/<frame> elements have non-empty titles and <table> markup has proper captions/headers (Lighthouse: frame-title, table-duplicate-name, table-fake-caption, td-has-header, th-has-data-cells).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var frames = document.querySelectorAll("iframe, frame");
                for (var i = 0; i < frames.length; i++) {
                    if (H.isHiddenFromAT(frames[i])) continue;
                    var title = (frames[i].getAttribute("title") || frames[i].getAttribute("aria-label") || "").trim();
                    if (!title) {
                        domNodes.push(frames[i]);
                        issues.push("<" + frames[i].tagName.toLowerCase() + "> missing title attribute");
                    }
                }
                var tables = document.querySelectorAll("table");
                for (var t = 0; t < tables.length; t++) {
                    var tbl = tables[t];
                    if (tbl.getAttribute("role") === "presentation" || tbl.getAttribute("role") === "none") continue;
                    var summary = (tbl.getAttribute("summary") || "").trim();
                    var cap = tbl.querySelector("caption");
                    if (summary && cap && summary.toLowerCase() === (cap.textContent || "").trim().toLowerCase()) {
                        domNodes.push(tbl);
                        issues.push("<table> summary duplicates <caption>");
                    }
                    var rows = tbl.querySelectorAll("tr");
                    if (rows.length >= 3 && tbl.querySelectorAll("th").length === 0) {
                        domNodes.push(tbl);
                        issues.push("Large data <table> has no <th> header cells");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["title", "summary"],
                    issues: issues
                };
            }
        },
        {
            name: "validDescendantLangAttributes",
            description: "Ensure every descendant [lang] attribute uses a valid BCP 47 language code (Lighthouse: valid-lang).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var els = document.querySelectorAll("body [lang]");
                var domNodes = [];
                for (var i = 0; i < els.length; i++) {
                    var l = (els[i].getAttribute("lang") || "").trim();
                    if (!H.isBCP47(l)) domNodes.push(els[i]);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["lang"]
                };
            }
        },
        {
            name: "focusVisibleIndicatorNotSuppressed",
            description: "WCAG 2.4.7 (Focus Visible) / 2.4.11: ensure stylesheets do not suppress :focus or :focus-visible outlines (outline: none / 0) without providing an alternative visible focus style (box-shadow, border, background, or :focus-visible override).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var sources = await H.allCssSources();
                var allCSS = sources.map(function (s) { return s.text; }).join("\n");
                var hasFocusVisibleStyle = /:focus-visible\s*\{[^}]*(outline|box-shadow|border)/i.test(allCSS);
                var issues = [];
                var re = /([^{};]*:focus(?:-visible)?[^{]*)\{([^}]*)\}/gi;
                var m;
                while ((m = re.exec(allCSS)) !== null) {
                    var sel = m[1].trim();
                    var body = m[2];
                    if (/:focus:not\(:focus-visible\)/i.test(sel)) continue;
                    var killsOutline = /outline\s*:\s*(none|0)(?:\s|;|$)/i.test(body) || /outline-style\s*:\s*none/i.test(body);
                    if (!killsOutline) continue;
                    var hasFallback = /(box-shadow|border|background|outline-color|outline-width)\s*:/i.test(body);
                    if (!hasFallback && !(/:focus\b/i.test(sel) && !/:focus-visible/i.test(sel) && hasFocusVisibleStyle)) {
                        issues.push("Focus outline suppressed without fallback on \"" + sel.slice(0, 80) + "\"");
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
            description: "WCAG 2.1 SC 1.4.11 (Non-text Contrast): verify visible UI controls (button, input, select, textarea) have >= 3.0:1 boundary or surface contrast against adjacent background.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var controls = document.querySelectorAll("button, input:not([type=hidden]), select, textarea");
                var domNodes = [];
                var issues = [];
                var checked = 0;
                for (var i = 0; i < controls.length; i++) {
                    var el = controls[i];
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el) || el.disabled) continue;
                    var cs = getComputedStyle(el);
                    var parentBg = H.effectiveBackground(el.parentElement || document.body);
                    if (!parentBg) continue;
                    var selfBg = H.parseColor(cs.backgroundColor);
                    var borderW = parseFloat(cs.borderTopWidth) || 0;
                    var borderC = borderW > 0 ? H.parseColor(cs.borderTopColor) : null;
                    var best = 0;
                    if (selfBg && selfBg[3] > 0.05) best = Math.max(best, H.contrastRatio(selfBg, parentBg));
                    if (borderC && borderC[3] > 0.05) best = Math.max(best, H.contrastRatio(borderC, parentBg));
                    if (best === 0) continue; // borderless text-style button (checked by text contrast)
                    checked++;
                    if (best + 0.05 < 3.0) {
                        domNodes.push(el);
                        issues.push(H.selectorHint(el) + " UI boundary contrast " + best.toFixed(2) + ":1 < 3.0:1 (WCAG 1.4.11)");
                    }
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes,
                    checkedControls: checked,
                    issues: issues
                };
            }
        },
        {
            name: "textSpacingAndReflowWCAG1412",
            description: "WCAG 2.1 SC 1.4.10 (Reflow) & 1.4.12 (Text Spacing): flag text blocks with fixed pixel height + overflow:hidden clipping text, and flag sub-11px unreadable visible body text.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var blocks = document.querySelectorAll("p, li, dd, blockquote, h1, h2, h3, h4, h5, h6");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < blocks.length; i++) {
                    var el = blocks[i];
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el)) continue;
                    var txt = (el.textContent || "").trim();
                    if (txt.length < 15) continue;
                    var cs = getComputedStyle(el);
                    var fs = parseFloat(cs.fontSize) || 16;
                    if (fs < 10.5) {
                        domNodes.push(el);
                        if (issues.length < 15) issues.push(H.selectorHint(el) + " font-size " + fs.toFixed(1) + "px (< 11px)");
                    }
                    if ((cs.overflowY === "hidden" || cs.overflow === "hidden") && el.scrollHeight > el.clientHeight + 3 && el.clientHeight > 0) {
                        domNodes.push(el);
                        if (issues.length < 15) issues.push(H.selectorHint(el) + " clips text vertically (scrollHeight " + el.scrollHeight + " > clientHeight " + el.clientHeight + ")");
                    }
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes.slice(0, 20),
                    issues: issues
                };
            }
        },
        {
            name: "wcagAAAEnhancedContrastMetrics",
            description: "WCAG 2.1 SC 1.4.6 (AAA Enhanced Contrast, >= 7:1 normal / >= 4.5:1 large): measures primary body prose contrast and reports the lowest observed ratio (advisory pass/warn).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var els = document.querySelectorAll("main p, main h1, main h2, main h3, article p");
                var minRatio = 99;
                var belowAAA = 0;
                var checked = 0;
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    if (!H.isVisuallyRendered(el) || H.isSrOnly(el)) continue;
                    if ((el.textContent || "").trim().length < 4) continue;
                    var cs = getComputedStyle(el);
                    var fg = H.parseColor(cs.color);
                    var bg = H.effectiveBackground(el);
                    if (!fg || !bg) continue;
                    checked++;
                    var fs = parseFloat(cs.fontSize) || 16;
                    var fw = parseInt(cs.fontWeight, 10) || 400;
                    var target = (fs >= 24 || (fs >= 18.66 && fw >= 700)) ? 4.5 : 7.0;
                    var ratio = H.contrastRatio(fg, bg);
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
            description: "WCAG 1.3.1 / WAI-ARIA Landmarks: when multiple landmarks of the same role (<nav>, <aside>, <section role=\"region\">) appear on a page, each must have a unique accessible name.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var landmarkRoles = ["navigation", "complementary", "region", "search"];
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < landmarkRoles.length; i++) {
                    var role = landmarkRoles[i];
                    var els = H.getElementsByRole(role).filter(function (el) { return !H.isHiddenFromAT(el); });
                    if (els.length <= 1) continue;
                    var names = new Map();
                    for (var j = 0; j < els.length; j++) {
                        var nm = (els[j].getAttribute("aria-label") || "").trim();
                        if (!nm && els[j].getAttribute("aria-labelledby")) {
                            nm = H.accessibleName(els[j]);
                        }
                        if (!nm) {
                            domNodes.push(els[j]);
                            issues.push("Multiple \"" + role + "\" landmarks (" + els.length + ") but instance lacks aria-label/aria-labelledby");
                        } else {
                            var key = nm.toLowerCase();
                            if (names.has(key)) {
                                domNodes.push(els[j]);
                                issues.push("Duplicate \"" + role + "\" landmark name: \"" + nm + "\"");
                            } else {
                                names.set(key, els[j]);
                            }
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["aria-label", "aria-labelledby", "role"],
                    issues: issues
                };
            }
        },
        {
            name: "identicalLinksSamePurposeWCAG244",
            description: "WCAG 2.4.4 / 2.4.9 (Link Purpose) & Lighthouse identical-links-same-purpose: ensure visible links with the same accessible name point to the same destination.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var links = document.querySelectorAll("a[href]");
                var byName = new Map();
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < links.length; i++) {
                    var a = links[i];
                    if (H.isHiddenFromAT(a)) continue;
                    var name = H.accessibleName(a).toLowerCase().replace(/\s+/g, " ").trim();
                    if (!name) continue;
                    var dest;
                    try { dest = new URL(a.getAttribute("href"), location.href).href; } catch (e) { dest = a.getAttribute("href"); }
                    if (!byName.has(name)) {
                        byName.set(name, { dest: dest, el: a });
                    } else if (byName.get(name).dest !== dest) {
                        domNodes.push(a);
                        issues.push("Identical link name \"" + name + "\" points to different URLs (" + byName.get(name).dest + " vs " + dest + ")");
                    }
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["href", "aria-label"],
                    issues: issues
                };
            }
        },
        {
            name: "ariaRequiredAttributesPresent",
            description: "WAI-ARIA 1.2 & Lighthouse aria-required-attr: ensure explicit ARIA roles declare all mandatory state/property attributes (checkbox/switch -> aria-checked, slider/spinbutton/scrollbar -> aria-valuenow, combobox -> aria-expanded, heading -> aria-level).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var reqs = {
                    checkbox: ["aria-checked"],
                    "switch": ["aria-checked"],
                    menuitemcheckbox: ["aria-checked"],
                    menuitemradio: ["aria-checked"],
                    slider: ["aria-valuenow"],
                    spinbutton: ["aria-valuenow"],
                    scrollbar: ["aria-controls", "aria-valuenow"],
                    combobox: ["aria-expanded"],
                    heading: ["aria-level"],
                    option: ["aria-selected"]
                };
                var domNodes = [];
                var issues = [];
                var els = document.querySelectorAll("[role]");
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    if (H.isHiddenFromAT(el)) continue;
                    var role = (el.getAttribute("role") || "").trim().toLowerCase().split(/\s+/)[0];
                    var needed = reqs[role];
                    if (!needed) continue;
                    // Native HTML controls provide implicit states
                    if (role === "checkbox" && el.tagName === "INPUT" && el.type === "checkbox") continue;
                    if (role === "slider" && el.tagName === "INPUT" && el.type === "range") continue;
                    if (role === "heading" && /^H[1-6]$/.test(el.tagName)) continue;
                    if (role === "option" && el.tagName === "OPTION") continue;
                    for (var j = 0; j < needed.length; j++) {
                        if (!el.hasAttribute(needed[j])) {
                            domNodes.push(el);
                            issues.push("role=\"" + role + "\" missing required attribute " + needed[j]);
                        }
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["role", "aria-checked", "aria-valuenow", "aria-expanded", "aria-level", "aria-selected"],
                    issues: issues
                };
            }
        },
        {
            name: "ariaAllowedAttributesForRole",
            description: "WAI-ARIA 1.2 & Lighthouse aria-allowed-attr: ensure role-specific ARIA attributes (aria-checked, aria-selected, aria-level, aria-pressed, aria-placeholder, aria-valuemin/max/now) are only placed on roles that permit them.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var allowedByAttr = {
                    "aria-checked": new Set(["checkbox", "menuitemcheckbox", "menuitemradio", "option", "radio", "switch", "treeitem"]),
                    "aria-selected": new Set(["gridcell", "option", "row", "tab", "columnheader", "rowheader", "treeitem"]),
                    "aria-pressed": new Set(["button"]),
                    "aria-level": new Set(["heading", "listitem", "row", "treeitem", "comment"]),
                    "aria-placeholder": new Set(["textbox", "searchbox", "combobox", "spinbutton"]),
                    "aria-valuenow": new Set(["meter", "progressbar", "scrollbar", "separator", "slider", "spinbutton"])
                };
                var attrs = Object.keys(allowedByAttr);
                var sel = attrs.map(function (a) { return "[" + a + "]"; }).join(",");
                var els = document.querySelectorAll(sel);
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    var role = H.computeRole(el) || "generic";
                    for (var j = 0; j < attrs.length; j++) {
                        if (el.hasAttribute(attrs[j]) && !allowedByAttr[attrs[j]].has(role)) {
                            domNodes.push(el);
                            issues.push(attrs[j] + " is not permitted on role=\"" + role + "\" (<" + el.tagName.toLowerCase() + ">)");
                        }
                    }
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
            name: "interactiveElementsKeyboardReachable",
            description: "WCAG 2.1.1 (Keyboard): ensure non-native elements with interactive ARIA roles (button, link, tab, checkbox, switch, menuitem, slider) are keyboard focusable via tabindex.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var interactiveRoles = new Set(["button", "link", "tab", "checkbox", "switch", "radio", "menuitem", "menuitemcheckbox", "menuitemradio", "slider", "textbox", "combobox"]);
                var nativeFocusable = new Set(["A", "BUTTON", "INPUT", "SELECT", "TEXTAREA", "SUMMARY"]);
                var els = document.querySelectorAll("[role]");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    if (H.isHiddenFromAT(el) || el.getAttribute("aria-disabled") === "true") continue;
                    var role = (el.getAttribute("role") || "").trim().toLowerCase().split(/\s+/)[0];
                    if (!interactiveRoles.has(role)) continue;
                    if (nativeFocusable.has(el.tagName)) continue;
                    if (!el.hasAttribute("tabindex")) {
                        domNodes.push(el);
                        issues.push("<" + el.tagName.toLowerCase() + " role=\"" + role + "\"> lacks tabindex for keyboard access");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["role", "tabindex"],
                    issues: issues
                };
            }
        },
        {
            name: "formGroupingAndErrorSemanticsWCAG331",
            description: "WCAG 3.3.1 / 3.3.2 (Error Identification & Grouping): ensure <fieldset> has a <legend>, and [aria-invalid=\"true\"] controls link to an error description via aria-errormessage or aria-describedby.",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var fsets = document.querySelectorAll("fieldset");
                for (var i = 0; i < fsets.length; i++) {
                    if (H.isHiddenFromAT(fsets[i])) continue;
                    var leg = fsets[i].querySelector(":scope > legend");
                    if (!leg || !(leg.textContent || "").trim()) {
                        domNodes.push(fsets[i]);
                        issues.push("<fieldset> missing non-empty <legend>");
                    }
                }
                var invalids = document.querySelectorAll("[aria-invalid=\"true\"]");
                for (var j = 0; j < invalids.length; j++) {
                    if (H.isHiddenFromAT(invalids[j])) continue;
                    if (!invalids[j].getAttribute("aria-errormessage") && !invalids[j].getAttribute("aria-describedby")) {
                        domNodes.push(invalids[j]);
                        issues.push("[aria-invalid=\"true\"] lacks aria-errormessage or aria-describedby");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["aria-invalid", "aria-errormessage", "aria-describedby"],
                    issues: issues
                };
            }
        },
        {
            name: "autoplayMediaAndMotionSafetyWCAG142",
            description: "WCAG 1.4.2 (Audio Control) & 2.2.2 (Pause, Stop, Hide): ensure autoplaying <audio>/<video> elements are muted or expose user controls, and flag unguarded infinite CSS animations.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var domNodes = [];
                var issues = [];
                var media = document.querySelectorAll("audio[autoplay], video[autoplay]");
                for (var i = 0; i < media.length; i++) {
                    var el = media[i];
                    if (!el.muted && !el.hasAttribute("controls")) {
                        domNodes.push(el);
                        issues.push("Autoplaying <" + el.tagName.toLowerCase() + "> is neither muted nor has controls");
                    }
                }
                var sources = await H.allCssSources();
                var allCSS = sources.map(function (s) { return s.text; }).join("\n");
                var hasInfinite = /animation(?:-iteration-count)?\s*:[^;]*\binfinite\b/i.test(allCSS);
                var hasPRM = /prefers-reduced-motion/i.test(allCSS);
                if (hasInfinite && !hasPRM) {
                    issues.push("Infinite CSS animation found without prefers-reduced-motion override");
                }
                return {
                    level: domNodes.length ? "fail" : (issues.length ? "warn" : "pass"),
                    domNodes: domNodes,
                    domAttributes: ["autoplay", "muted", "controls"],
                    issues: issues
                };
            }
        }
    ]
};
