public import AemiCSS
internal import AemiJSON
public import EsperluetteCore
public import EsperluetteHTML
internal import HTTPCore
public import HTTPServer

/// Shared client + server field validation rule used by ``AmpersandValidator`` and ``LiveForm``.
public struct AmpersandFieldRule: Sendable, Hashable {
    public let field: String
    public let minLength: Int?
    public let maxLength: Int?
    public let asciiSlugOnly: Bool
    public let intRange: ClosedRange<Int>?
    public let message: String

    public init(
        field: String,
        minLength: Int? = nil,
        maxLength: Int? = nil,
        asciiSlugOnly: Bool = false,
        intRange: ClosedRange<Int>? = nil,
        message: String
    ) {
        self.field = field
        self.minLength = minLength
        self.maxLength = maxLength
        self.asciiSlugOnly = asciiSlugOnly
        self.intRange = intRange
        self.message = message
    }
}

/// Shared server-side validator producing structured `422 Unprocessable Entity` responses
/// compatible with ``LiveForm``'s automatic error-banner binding.
public struct AmpersandValidationResult: Encodable, Sendable, Equatable {
    public let error: String
    public let fields: [String: String]

    public var isValid: Bool { fields.isEmpty }

    public init(fields: [String: String]) {
        self.fields = fields
        self.error = fields.values.sorted().joined(separator: " ")
    }

    /// Returns a `422 Unprocessable Entity` JSON response for invalid form submissions.
    public func unprocessableResponse() -> ServerResponse {
        let bytes = (try? AemiJSON.JSONEncoder().encodeToBytes(self)) ?? Array("{\"error\":\"Validation failed\"}".utf8)
        var headers = HTTPFields()
        _ = headers.setValue("application/json; charset=utf-8", for: .contentType)
        _ = headers.setValue("no-store", for: .cacheControl)
        return ServerResponse(HTTPResponse(status: .unprocessableContent, headerFields: headers), body: bytes)
    }
}

/// Evaluates declarative ``AmpersandFieldRule`` arrays against string or integer field maps.
public enum AmpersandValidator {
    public static func validate(
        strings: [String: String],
        ints: [String: Int] = [:],
        rules: [AmpersandFieldRule]
    ) -> AmpersandValidationResult {
        var errors: [String: String] = [:]
        for rule in rules {
            if let value = strings[rule.field] {
                let trimmed = value.trimmingCharacters(in: { $0 == " " || $0 == "\n" || $0 == "\t" })
                if let minLength = rule.minLength, trimmed.count < minLength {
                    errors[rule.field] = rule.message
                    continue
                }
                if let maxLength = rule.maxLength, trimmed.count > maxLength {
                    errors[rule.field] = rule.message
                    continue
                }
                if rule.asciiSlugOnly, !Self.isLowercaseSlug(trimmed) {
                    errors[rule.field] = rule.message
                    continue
                }
            }
            if let range = rule.intRange, let num = ints[rule.field], !range.contains(num) {
                errors[rule.field] = rule.message
            }
        }
        return AmpersandValidationResult(fields: errors)
    }

    private static func isLowercaseSlug(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        for b in text.utf8 {
            let isLower = b >= 97 && b <= 122
            let isDigit = b >= 48 && b <= 57
            let isDash = b == 45
            if !isLower && !isDigit && !isDash { return false }
        }
        return true
    }
}

extension String {
    fileprivate func trimmingCharacters(in predicate: (Character) -> Bool) -> String {
        var start = startIndex
        var end = endIndex
        while start < end && predicate(self[start]) { start = index(after: start) }
        while end > start {
            let prev = index(before: end)
            guard predicate(self[prev]) else { break }
            end = prev
        }
        return String(self[start ..< end])
    }
}

/// Declarative single-step or multi-step HTML5 `<form>` bound to ``AmpersandKernel/Features/forms``.
///
/// Automatically collects JSON fields from `<input>`, `<select>`, and `<textarea>` elements,
/// enforces native HTML5 constraints per step before advancing, POSTs JSON to `action`, and binds
/// `422`/`403` server error payloads straight into `errorBannerID` without hand-written `fetch` glue.
public struct LiveForm: HTMLPrimitive {
    public typealias Body = Never

    public let id: String
    public let action: String
    public let method: String
    public let classes: [CSSClass]
    public let errorBannerID: String?
    public let statusBannerID: String?
    public let resetOnSuccess: Bool
    public let closeDialogID: String?
    public let children: [HTMLTreeEntry]

    // swiftlint:disable:next function_parameter_count
    public init(
        id: String,
        action: String,
        method: String = "POST",
        classes: [CSSClass] = [],
        errorBannerID: String? = nil,
        statusBannerID: String? = nil,
        resetOnSuccess: Bool = false,
        closeDialogID: String? = nil,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.id = id
        self.action = action
        self.method = method
        self.classes = classes
        self.errorBannerID = errorBannerID
        self.statusBannerID = statusBannerID
        self.resetOnSuccess = resetOnSuccess
        self.closeDialogID = closeDialogID
        self.children = content()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var attrs: [(String, String?)] = [
            ("id", id),
            ("action", action),
            ("method", method),
            ("data-es-form", id),
            ("data-es-action", action)
        ]
        if let errorBannerID { attrs.append(("data-es-err-banner", errorBannerID)) }
        if let statusBannerID { attrs.append(("data-es-ok-banner", statusBannerID)) }
        if resetOnSuccess { attrs.append(("data-es-reset", "1")) }
        if let closeDialogID { attrs.append(("data-es-close-dialog", closeDialogID)) }
        if !classes.isEmpty {
            let resolved = classes.map { session.emitCSSClassName(for: $0, mode: scope.mode) }.joined(separator: " ")
            attrs.append(("class", resolved))
        }
        session.html.openTag("form", attributes: attrs)
        for child in children {
            child.render(into: &session, scope: scope)
        }
        session.html.closeTag("form")
    }
}
