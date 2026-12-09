public import EsperluetteCore

/// Result of two-pass CSS linking: minified, layer-ordered CSS plus the compaction mapping used
/// during HTML emission.
public struct LinkedStyleSheet: Sendable, Hashable {
    public let css: String
    public let prunedRuleCount: Int
    public let mergedSelectorCount: Int
    public let classMap: [String: String]

    public init(css: String, prunedRuleCount: Int, mergedSelectorCount: Int, classMap: [String: String]) {
        self.css = css
        self.prunedRuleCount = prunedRuleCount
        self.mergedSelectorCount = mergedSelectorCount
        self.classMap = classMap
    }
}

/// Two-pass CSS linker:
/// 1. Tree-shakes any ``CSSRule`` whose required ``StyleToken``s were not emitted in the HTML.
/// 2. Rewrites class tokens using ``ClassCompactor`` (semantic names in `.debug`, compact `a`, `b`,
///    ... in `.release`).
/// 3. Deduplicates identical declaration blocks within each `(layer, condition)` group by merging
///    selectors (StyleX / Lightning CSS pattern) and emits minified `@layer` CSS.
public enum CSSLinker {
    public static func link(
        rules: [CSSRule],
        usedTokens: Set<StyleToken>,
        mode: RenderMode,
        compactor: ClassCompactor
    ) -> LinkedStyleSheet {
        let usedNames = Set(usedTokens.map(\.name))
        var pruned = 0
        var unlayeredAtRules: [String] = []
        var seenAtRules: Set<String> = []
        var buckets: [BucketKey: [SelectorEntry]] = [:]

        for rule in rules {
            switch rule {
                case .styled(let layer, let token, let suffix, let condition, let declarations):
                    guard usedNames.contains(token.name), !declarations.isEmpty else {
                        pruned += 1
                        continue
                    }
                    let emitted = emitName(for: token, mode: mode, compactor: compactor)
                    let selector = ".\(emitted)\(rewriteTokens(in: suffix, mode: mode, compactor: compactor))"
                    appendEntry(
                        selector: selector,
                        declarations: declarations,
                        layer: layer,
                        condition: condition,
                        to: &buckets
                    )

                case .selector(let layer, let rawSelector, let required, let condition, let declarations):
                    let hasMatch = required.isEmpty || required.contains { usedNames.contains($0.name) }
                    guard hasMatch, !declarations.isEmpty else {
                        pruned += 1
                        continue
                    }
                    let selector = rewriteTokens(in: rawSelector, mode: mode, compactor: compactor)
                    appendEntry(
                        selector: selector,
                        declarations: declarations,
                        layer: layer,
                        condition: condition,
                        to: &buckets
                    )

                case .atRule(let header, let body, let required):
                    if !required.isEmpty && !required.contains(where: { usedNames.contains($0.name) }) {
                        pruned += 1
                        continue
                    }
                    let rendered = "\(CSSMinifier.minifyValue(header)){\(CSSMinifier.minifyValue(body))}"
                    if seenAtRules.insert(rendered).inserted {
                        unlayeredAtRules.append(rendered)
                    }
            }
        }

        let (css, mergedCount) = emitCSS(unlayeredAtRules: unlayeredAtRules, buckets: buckets)
        var classMap: [String: String] = [:]
        for token in usedTokens {
            classMap[token.name] = emitName(for: token, mode: mode, compactor: compactor)
        }
        return LinkedStyleSheet(
            css: css,
            prunedRuleCount: pruned,
            mergedSelectorCount: mergedCount,
            classMap: classMap
        )
    }

    private struct BucketKey: Hashable {
        let layer: CSSLayer
        let condition: CSSCondition?
    }

    private struct SelectorEntry {
        let selector: String
        let body: String
    }

    private static func appendEntry(
        selector: String,
        declarations: [CSSDeclaration],
        layer: CSSLayer,
        condition: CSSCondition?,
        to buckets: inout [BucketKey: [SelectorEntry]]
    ) {
        let body = declarations.map(\.minified).joined(separator: ";")
        buckets[BucketKey(layer: layer, condition: condition), default: []]
            .append(
                SelectorEntry(selector: selector, body: body)
            )
    }

    private static func emitName(for token: StyleToken, mode: RenderMode, compactor: ClassCompactor) -> String {
        if mode == .debug || token.preserveName { return token.name }
        return compactor.mappedName(for: token.name) ?? token.name
    }

    /// Rewrites `.semanticName` occurrences inside compound selectors when compacting in release.
    private static func rewriteTokens(in selector: String, mode: RenderMode, compactor: ClassCompactor) -> String {
        guard mode == .release else { return selector }
        let bytes = Array(selector.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == UInt8(ascii: ".") {
                out.append(b)
                i += 1
                let start = i
                while i < bytes.count && isIdentByte(bytes[i]) { i += 1 }
                if i > start {
                    let ident = String(decoding: bytes[start ..< i], as: UTF8.self)
                    let mapped = compactor.mappedName(for: ident) ?? ident
                    out.append(contentsOf: mapped.utf8)
                }
            } else {
                out.append(b)
                i += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func isIdentByte(_ b: UInt8) -> Bool {
        (b >= UInt8(ascii: "a") && b <= UInt8(ascii: "z"))
            || (b >= UInt8(ascii: "A") && b <= UInt8(ascii: "Z"))
            || (b >= UInt8(ascii: "0") && b <= UInt8(ascii: "9"))
            || b == UInt8(ascii: "-") || b == UInt8(ascii: "_")
    }

    private static func emitCSS(
        unlayeredAtRules: [String],
        buckets: [BucketKey: [SelectorEntry]]
    ) -> (String, Int) {
        var parts: [String] = []
        var mergedCount = 0
        if !buckets.isEmpty {
            parts.append(CSSLayer.orderDeclaration)
        }
        parts.append(contentsOf: unlayeredAtRules)

        for layer in CSSLayer.allCases {
            var layerBody: [String] = []
            // Emit unconditional rules first, then conditional (@media/@supports/@container) in stable order.
            let matchingKeys = buckets.keys.filter { $0.layer == layer }
                .sorted { lhs, rhs in
                    sortKey(lhs.condition) < sortKey(rhs.condition)
                }
            for key in matchingKeys {
                guard let entries = buckets[key] else { continue }
                let (block, merged) = mergeDeclarations(entries)
                mergedCount += merged
                if let cond = key.condition {
                    layerBody.append("\(cond.preamble){\(block)}")
                } else {
                    layerBody.append(block)
                }
            }
            if !layerBody.isEmpty {
                parts.append("@layer \(layer.name){\(layerBody.joined())}")
            }
        }
        return (parts.joined(), mergedCount)
    }

    private static func sortKey(_ condition: CSSCondition?) -> String {
        guard let condition else { return "" }
        return condition.preamble
    }

    /// Merges adjacent or identical declaration bodies within a single bucket without reordering
    /// rules whose selectors would change cascade precedence.
    private static func mergeDeclarations(_ entries: [SelectorEntry]) -> (String, Int) {
        var order: [String] = []
        var selectorsByBody: [String: [String]] = [:]
        var merged = 0

        for entry in entries {
            if var existing = selectorsByBody[entry.body] {
                if !existing.contains(entry.selector) {
                    existing.append(entry.selector)
                    selectorsByBody[entry.body] = existing
                    merged += 1
                }
            } else {
                order.append(entry.body)
                selectorsByBody[entry.body] = [entry.selector]
            }
        }

        let joined =
            order.compactMap { body -> String? in
                guard let selectors = selectorsByBody[body] else { return nil }
                return "\(selectors.joined(separator: ",")){\(body)}"
            }
            .joined()
        return (joined, merged)
    }
}
