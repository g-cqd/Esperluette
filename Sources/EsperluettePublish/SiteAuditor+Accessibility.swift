internal import AemiHTML
internal import Foundation

extension SiteAuditor {
    /// WCAG 2.5.3 (Label in Name): when an interactive `<a>` or `<button>` declares an explicit
    /// `aria-label`, its visible text must appear verbatim (case- and whitespace-normalized) inside
    /// that accessible name so voice-control and screen-reader users get consistent naming.
    static func auditAccessibleNames(
        _ doc: HTMLDocument,
        nodes: [HTMLDocument.Node],
        path: String,
        findings: inout [AuditFinding]
    ) {
        for node in nodes where doc.isElement(node, "a") || doc.isElement(node, "button") {
            guard let rawAria = attrString("aria-label", of: node, in: doc) else { continue }
            let ariaNorm = normalizeAccessibleText(rawAria)
            guard !ariaNorm.isEmpty else { continue }
            let visibleNorm = normalizeAccessibleText(visibleText(of: node, in: doc))
            guard !visibleNorm.isEmpty else { continue }
            if !ariaNorm.contains(visibleNorm) {
                recordError(
                    "a11y.labelInName",
                    "aria-label '\(rawAria)' does not contain visible label '\(visibleNorm)' (WCAG 2.5.3)",
                    path: path,
                    into: &findings
                )
            }
        }
    }

    /// WCAG 4.1.2 (Name, Role, Value): every interactive `<input>` must have an associated
    /// `<label for="...">`, an enclosing `<label>`, or an explicit `aria-label`/`aria-labelledby`.
    static func auditFormLabels(
        _ doc: HTMLDocument,
        nodes: [HTMLDocument.Node],
        path: String,
        findings: inout [AuditFinding]
    ) {
        var labelTargets: Set<String> = []
        for node in nodes where doc.isElement(node, "label") {
            if let target = attrString("for", of: node, in: doc), !target.isEmpty {
                labelTargets.insert(target)
            }
        }
        let exemptTypes: Set<String> = ["hidden", "submit", "reset", "button", "image"]
        for node in nodes where doc.isElement(node, "input") {
            let inputType = (attrString("type", of: node, in: doc) ?? "text").lowercased()
            if exemptTypes.contains(inputType) { continue }
            if let aria = attrString("aria-label", of: node, in: doc),
                !aria.trimmingCharacters(in: .whitespaces).isEmpty
            {
                continue
            }
            if let labelledBy = attrString("aria-labelledby", of: node, in: doc), !labelledBy.isEmpty {
                continue
            }
            if let id = attrString("id", of: node, in: doc), labelTargets.contains(id) {
                continue
            }
            if hasLabelAncestor(node, in: doc) { continue }
            recordError(
                "a11y.inputLabel",
                "<input type=\"\(inputType)\"> has no associated <label> or aria-label (WCAG 4.1.2)",
                path: path,
                into: &findings
            )
        }
    }

    /// Validates ARD 1.0 catalog metadata (`extraCatalogEntries`) so vector index embeddings have
    /// at least 2 representative queries per catalog entry.
    public static func auditAgentDiscovery(_ config: AgentDiscoveryConfig) -> [AuditFinding] {
        guard config.enabled else { return [] }
        var findings: [AuditFinding] = []
        for entry in config.extraCatalogEntries where entry.representativeQueries.count < 2 {
            findings.append(
                AuditFinding(
                    severity: .warning,
                    path: "/.well-known/ai-catalog.json",
                    rule: "ard.representativeQueries",
                    message:
                        "'\(entry.displayName)' has \(entry.representativeQueries.count) representative query; ARD recommends 2 to 5"
                )
            )
        }
        return findings
    }

    private static func hasLabelAncestor(_ node: HTMLDocument.Node, in doc: HTMLDocument) -> Bool {
        var cursor = doc.parent(node)
        while !cursor.isNone {
            if doc.isElement(cursor, "label") { return true }
            cursor = doc.parent(cursor)
        }
        return false
    }

    private static func visibleText(of node: HTMLDocument.Node, in doc: HTMLDocument) -> String {
        var parts: [String] = []
        collectVisibleText(node, in: doc, into: &parts)
        return parts.joined(separator: " ")
    }

    private static func collectVisibleText(
        _ node: HTMLDocument.Node,
        in doc: HTMLDocument,
        into parts: inout [String]
    ) {
        var child = doc.firstChild(node)
        while !child.isNone {
            switch doc.kind(child) {
                case .text:
                    let raw = String(decoding: doc.data(child), as: UTF8.self)
                    if !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        parts.append(raw)
                    }
                case .element:
                    if attrString("aria-hidden", of: child, in: doc)?.lowercased() == "true" {
                        child = doc.nextSibling(child)
                        continue
                    }
                    if doc.isElement(child, "svg") || doc.isElement(child, "script") || doc.isElement(child, "style") {
                        child = doc.nextSibling(child)
                        continue
                    }
                    collectVisibleText(child, in: doc, into: &parts)
                default:
                    break
            }
            child = doc.nextSibling(child)
        }
    }

    private static func normalizeAccessibleText(_ raw: String) -> String {
        let stripped = raw.lowercased().unicodeScalars
            .map { scalar -> Character in
                (CharacterSet.alphanumerics.contains(scalar)) ? Character(scalar) : " "
            }
        return String(stripped)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
