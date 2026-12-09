public import EsperluetteCore
public import Foundation

/// SwiftUI-parity escaped text node supporting verbatim strings, `.xcstrings` keys/resources,
/// and `Foundation.FormatStyle` automatically bound to the active render-scope `Locale`.
public struct Text: HTMLPrimitive {
    public typealias Body = Never

    public let value: HTMLTextValue

    /// Verbatim text node.
    public init(_ content: String) {
        self.value = .verbatim(content)
    }

    /// Explicit verbatim text node.
    public init(verbatim content: String) {
        self.value = .verbatim(content)
    }

    /// Localized catalog key resolved lazily against the enclosing `RenderScope`'s locale.
    public init(localized key: String, table: String = "Localizable", arguments: [String] = []) {
        self.value = .localized(key, table: table, arguments: arguments)
    }

    /// Locale-aware `Foundation.FormatStyle` text node (numbers, dates, lists, intervals, measurements).
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F)
    where F.FormatOutput == String, F.FormatInput: Sendable, F: Sendable {
        self.value = .formatted(input, format: format)
    }

    /// Dynamic scope-resolved text node (used by `EsperluetteLocalization` extensions).
    public init(_ resolver: @escaping @Sendable (RenderScope) -> String) {
        self.value = .dynamic(resolver)
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let resolved = value.resolve(in: scope)
        session.html.appendEscapedText(resolved)
        session.markdown.append(resolved)
    }
}
