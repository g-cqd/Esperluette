public import AemiHTML

/// Complete build-time W3C Nu HTML5 / WHATWG Living Standard DOM validator.
///
/// Translates the core rule set of the W3C Nu HTML Checker (`validator/validator`) into native
/// Swift over `AemiHTML.HTMLDocument`, complementing compile-time HTML5 DSL category checking.
public enum WHATWGValidator {
    static let interactiveTags = Set(
        "a button details embed iframe label select textarea".split(separator: " ").map(String.init)
    )
    static let flowOnlyBlockTags = Set(
        "address article aside blockquote details dialog div dl fieldset figure footer form h1 h2 h3 h4 h5 h6 header hgroup hr main nav ol p pre search section table ul"
            .split(separator: " ").map(String.init)
    )
    static let labelableTags = Set(
        "button input meter output progress select textarea".split(separator: " ").map(String.init)
    )
    private static let obsoleteTags = Set(
        "acronym applet basefont big blink center dir font frame frameset isindex keygen marquee menuitem nobr noembed noframes param plaintext rb rtc strike tt xmp"
            .split(separator: " ").map(String.init)
    )
    private static let validRoles = Set(
        "alert alertdialog application article banner button cell checkbox columnheader combobox complementary contentinfo definition dialog directory document feed figure form grid gridcell group heading img link list listbox listitem log main marquee math menu menubar menuitem menuitemcheckbox menuitemradio navigation none note option presentation progressbar radio radiogroup region row rowgroup rowheader scrollbar search searchbox separator slider spinbutton status switch tab table tablist tabpanel term textbox timer toolbar tooltip tree treegrid treeitem"
            .split(separator: " ").map(String.init)
    )
    private static let namingProhibitedTags = Set(
        "span div p strong em code sub sup del ins b i s small u caption".split(separator: " ").map(String.init)
    )
    private static let namingProhibitedRoles = Set(
        "caption code deletion emphasis generic insertion none paragraph presentation strong subscript superscript"
            .split(separator: " ").map(String.init)
    )

    public static func validate(document: HTMLDocument, route: String) -> [AuditFinding] {
        var findings: [AuditFinding] = []
        var mainCount = 0
        var seenIDs: Set<String> = []
        var idRefs: [(attr: String, ids: [String])] = []
        var hasTitle = false
        var hasCharset = false
        var hasLang = false

        for node in document.descendants(of: document.root) where document.kind(node) == .element {
            let tag = String(decoding: document.name(node), as: UTF8.self).lowercased()
            if obsoleteTags.contains(tag) {
                findings.append(
                    err(route, "w3c.obsolete-element", "Obsolete HTML element <\(tag)> is not allowed in HTML5")
                )
            }
            if tag == "title" { hasTitle = true }

            let attrs = collectAttributes(of: node, in: document)
            if tag == "html", let lang = attrs["lang"], !lang.isEmpty { hasLang = true }
            if tag == "meta", attrs["charset"]?.lowercased() == "utf-8" { hasCharset = true }
            if tag == "main", attrs["hidden"] == nil { mainCount += 1 }

            checkAttributes(tag: tag, attrs: attrs, route: route, seenIDs: &seenIDs, idRefs: &idRefs, into: &findings)
            checkDirectParent(node: node, tag: tag, in: document, route: route, into: &findings)
            checkAncestors(of: node, tag: tag, in: document, route: route, into: &findings)
            checkElementSpecific(node: node, tag: tag, attrs: attrs, in: document, route: route, into: &findings)
        }

        if !hasLang {
            findings.append(err(route, "w3c.html-lang", "<html> element must declare a non-empty lang attribute"))
        }
        if !hasTitle { findings.append(err(route, "w3c.head-title", "Document <head> must contain a <title> element")) }
        if !hasCharset {
            findings.append(err(route, "w3c.meta-charset", "Document <head> must declare <meta charset=\"utf-8\">"))
        }
        if mainCount > 1 {
            findings.append(
                err(route, "whatwg.single-main", "Page has \(mainCount) visible <main> landmarks (maximum 1)")
            )
        }
        for ref in idRefs {
            for target in ref.ids where !seenIDs.contains(target) {
                findings.append(
                    err(
                        route,
                        "w3c.dangling-idref",
                        "\(ref.attr)=\"\(target)\" references an id not present in the document"
                    )
                )
            }
        }
        return findings
    }

    private static func collectAttributes(of node: HTMLDocument.Node, in document: HTMLDocument) -> [String: String] {
        var map: [String: String] = [:]
        for attr in document.attributes(of: node) {
            map[String(decoding: attr.name, as: UTF8.self).lowercased()] = String(decoding: attr.value, as: UTF8.self)
        }
        return map
    }

    // swiftlint:disable:next function_parameter_count
    private static func checkAttributes(
        tag: String,
        attrs: [String: String],
        route: String,
        seenIDs: inout Set<String>,
        idRefs: inout [(attr: String, ids: [String])],
        into findings: inout [AuditFinding]
    ) {
        if attrs["style"] != nil {
            findings.append(
                err(route, "csp.no-inline-style", "<\(tag)> contains a forbidden inline style=\"\" attribute")
            )
        }
        if let id = attrs["id"] {
            if id.isEmpty || id.contains(where: \.isWhitespace) {
                findings.append(
                    err(route, "w3c.invalid-id", "<\(tag)> id=\"\(id)\" must be non-empty and contain no whitespace")
                )
            } else if !seenIDs.insert(id).inserted {
                findings.append(err(route, "w3c.duplicate-id", "Duplicate id=\"\(id)\" in document"))
            }
        }
        if let role = attrs["role"], !validRoles.contains(role.lowercased()) {
            findings.append(err(route, "w3c.invalid-role", "<\(tag)> has invalid WAI-ARIA role=\"\(role)\""))
        }
        if attrs["aria-label"] != nil || attrs["aria-labelledby"] != nil {
            let role = attrs["role"]?.lowercased()
            let prohibited =
                (role != nil && namingProhibitedRoles.contains(role ?? ""))
                || (role == nil && namingProhibitedTags.contains(tag))
            if prohibited {
                findings.append(
                    err(
                        route,
                        "w3c.aria-naming-prohibited",
                        "aria-label/aria-labelledby is prohibited on <\(tag)> without a valid non-generic ARIA role"
                    )
                )
            }
        }
        for refAttr in ["aria-labelledby", "aria-describedby", "aria-controls"] {
            if let val = attrs[refAttr] {
                let ids = val.split(whereSeparator: \.isWhitespace).map(String.init)
                if !ids.isEmpty { idRefs.append((refAttr, ids)) }
            }
        }
        if tag == "label", let forID = attrs["for"], !forID.isEmpty { idRefs.append(("for", [forID])) }
        if attrs["aria-hidden"] == "true" {
            let isFocusable =
                tag == "a" || tag == "button" || tag == "input"
                || (attrs["tabindex"].flatMap(Int.init).map { $0 >= 0 } ?? false)
            if isFocusable {
                findings.append(
                    err(route, "w3c.aria-hidden-focusable", "Focusable <\(tag)> must not have aria-hidden=\"true\"")
                )
            }
        }
        for dimAttr in ["width", "height"] where tag == "img" || tag == "video" {
            if let raw = attrs[dimAttr], Int(raw).map({ $0 < 0 }) ?? true {
                findings.append(
                    err(route, "w3c.invalid-dimension", "<\(tag)> \(dimAttr)=\"\(raw)\" must be a non-negative integer")
                )
            }
        }
    }

    static func err(_ route: String, _ rule: String, _ message: String) -> AuditFinding {
        AuditFinding(severity: .error, path: route, rule: rule, message: message)
    }
}
