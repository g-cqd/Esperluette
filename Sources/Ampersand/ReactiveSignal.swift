internal import AemiJSON

/// Phantom-typed handle for a client-side push-pull signal (`Signal<Double>("markPrice", initial: 0)`),
/// eliminating raw stringly-typed `.signal("...")` expressions and typo bugs.
///
/// Signals hold mutable client state and participate in typed Swift expressions (`+`, `-`, `*`, `!`)
/// that compile to glitch-free reactive graph reads in `es-kernel.js`.
///
/// ```swift
/// let count = Signal<Int>("count", initial: 0)
/// let doubled = Derived<Int>("doubled", count.expr * .int(2))
/// ```
public struct Signal<Value: Encodable & Sendable>: Sendable, Hashable {
    /// Stable identifier used in ``ReactiveIRModule`` and `rt.get(id)` / `rt.set(id, value)`.
    public let id: String
    /// Canonical sorted-key JSON encoding of the signal's initial value.
    public let initialJSON: String

    /// Declares a reactive signal with a stable identifier and JSON-encodable initial value.
    public init(_ id: String, initial: Value) {
        self.id = id
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        if let bytes = try? encoder.encodeToBytes(initial) {
            self.initialJSON = String(decoding: bytes, as: UTF8.self)
        } else {
            self.initialJSON = "null"
        }
    }

    /// Reference to this signal inside a ``ReactiveExpr``.
    public var expr: ReactiveExpr { .signal(id) }
    /// Declaration entry to register in ``ReactiveIRModule/signals``.
    public var decl: ReactiveIRModule.SignalDecl { .init(id: id, initialJSON: initialJSON) }
}

/// Phantom-typed handle for a lazy, glitch-free computed value in the client reactive DAG.
///
/// Derived values recompute only when an upstream dependency actually changes and a downstream
/// binding or effect reads them, eliminating intermediate "diamond" glitches.
public struct Derived<Value: Sendable>: Sendable, Hashable {
    /// Stable identifier used in ``ReactiveIRModule`` and `rt.get(id)`.
    public let id: String
    /// Pure client expression evaluated whenever an upstream dependency is dirty.
    public let expression: ReactiveExpr

    /// Declares a derived reactive value computed from `expression`.
    public init(_ id: String, _ expression: ReactiveExpr) {
        self.id = id
        self.expression = expression
    }

    /// Reference to this derived node inside another ``ReactiveExpr`` or DOM binding.
    public var expr: ReactiveExpr { .derived(id) }
    /// Declaration entry to register in ``ReactiveIRModule/derived``.
    public var decl: ReactiveIRModule.DerivedDecl { .init(id: id, expr: expression) }
}

// MARK: - Ergonomic Swift Operators for Tierless ReactiveExpr

extension ReactiveExpr {
    /// Emits `lhs + rhs` in the compiled reactive expression.
    public static func + (lhs: Self, rhs: Self) -> Self { .binary(.add, lhs, rhs) }
    /// Emits `lhs - rhs` in the compiled reactive expression.
    public static func - (lhs: Self, rhs: Self) -> Self { .binary(.sub, lhs, rhs) }
    /// Emits `lhs * rhs` in the compiled reactive expression.
    public static func * (lhs: Self, rhs: Self) -> Self { .binary(.mul, lhs, rhs) }
    /// Emits strict equality (`lhs === rhs`) in the compiled reactive expression.
    public static func ==~ (lhs: Self, rhs: Self) -> Self { .binary(.eq, lhs, rhs) }
    /// Emits strict inequality (`lhs !== rhs`) in the compiled reactive expression.
    public static func !=~ (lhs: Self, rhs: Self) -> Self { .binary(.neq, lhs, rhs) }
    /// Emits `lhs < rhs` in the compiled reactive expression.
    public static func < (lhs: Self, rhs: Self) -> Self { .binary(.lt, lhs, rhs) }
    /// Emits `lhs <= rhs` in the compiled reactive expression.
    public static func <= (lhs: Self, rhs: Self) -> Self { .binary(.lte, lhs, rhs) }
    /// Emits `lhs > rhs` in the compiled reactive expression.
    public static func > (lhs: Self, rhs: Self) -> Self { .binary(.gt, lhs, rhs) }
    /// Emits `lhs >= rhs` in the compiled reactive expression.
    public static func >= (lhs: Self, rhs: Self) -> Self { .binary(.gte, lhs, rhs) }
    /// Emits logical AND (`lhs && rhs`) in the compiled reactive expression.
    public static func && (lhs: Self, rhs: Self) -> Self { .binary(.and, lhs, rhs) }
    /// Emits logical OR (`lhs || rhs`) in the compiled reactive expression.
    public static func || (lhs: Self, rhs: Self) -> Self { .binary(.or, lhs, rhs) }
    /// Emits logical negation (`!value`) in the compiled reactive expression.
    public static prefix func ! (value: Self) -> Self { .not(value) }

    /// Emits a ternary expression (`self ? trueBranch : falseBranch`).
    public func when(then trueBranch: Self, else falseBranch: Self) -> Self {
        .ternary(cond: self, then: trueBranch, else: falseBranch)
    }
}

infix operator ==~ : ComparisonPrecedence
infix operator !=~ : ComparisonPrecedence

extension Signal {
    public static func + <Other>(lhs: Self, rhs: Signal<Other>) -> ReactiveExpr { lhs.expr + rhs.expr }
    public static func + (lhs: Self, rhs: ReactiveExpr) -> ReactiveExpr { lhs.expr + rhs }
    public static func + (lhs: ReactiveExpr, rhs: Self) -> ReactiveExpr { lhs + rhs.expr }
    public static func - <Other>(lhs: Self, rhs: Signal<Other>) -> ReactiveExpr { lhs.expr - rhs.expr }
    public static func - (lhs: ReactiveExpr, rhs: Self) -> ReactiveExpr { lhs - rhs.expr }
    public static func * <Other>(lhs: Self, rhs: Signal<Other>) -> ReactiveExpr { lhs.expr * rhs.expr }
    public static func * (lhs: Self, rhs: ReactiveExpr) -> ReactiveExpr { lhs.expr * rhs }
    public static prefix func ! (value: Self) -> ReactiveExpr { !value.expr }
}

extension Derived {
    public static func - <Other>(lhs: Self, rhs: Signal<Other>) -> ReactiveExpr { lhs.expr - rhs.expr }
    public static func + <Other>(lhs: Self, rhs: Signal<Other>) -> ReactiveExpr { lhs.expr + rhs.expr }
}
