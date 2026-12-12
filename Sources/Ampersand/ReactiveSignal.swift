internal import AemiJSON

/// Phantom-typed handle for a client-side push-pull signal (`Signal<Double>("markPrice", initial: 0)`),
/// eliminating raw stringly-typed `.signal("...")` expressions and typo bugs.
public struct Signal<Value: Encodable & Sendable>: Sendable, Hashable {
    public let id: String
    public let initialJSON: String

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

    public var expr: ReactiveExpr { .signal(id) }
    public var decl: ReactiveIRModule.SignalDecl { .init(id: id, initialJSON: initialJSON) }
}

/// Phantom-typed handle for a glitch-free derived signal (`Derived<Double>("totalEquity") { ... }`).
public struct Derived<Value: Sendable>: Sendable, Hashable {
    public let id: String
    public let expression: ReactiveExpr

    public init(_ id: String, _ expression: ReactiveExpr) {
        self.id = id
        self.expression = expression
    }

    public var expr: ReactiveExpr { .derived(id) }
    public var decl: ReactiveIRModule.DerivedDecl { .init(id: id, expr: expression) }
}

// MARK: - Ergonomic Swift Operators for Tierless ReactiveExpr

extension ReactiveExpr {
    public static func + (lhs: Self, rhs: Self) -> Self { .binary(.add, lhs, rhs) }
    public static func - (lhs: Self, rhs: Self) -> Self { .binary(.sub, lhs, rhs) }
    public static func * (lhs: Self, rhs: Self) -> Self { .binary(.mul, lhs, rhs) }
    public static func ==~ (lhs: Self, rhs: Self) -> Self { .binary(.eq, lhs, rhs) }
    public static func !=~ (lhs: Self, rhs: Self) -> Self { .binary(.neq, lhs, rhs) }
    public static func < (lhs: Self, rhs: Self) -> Self { .binary(.lt, lhs, rhs) }
    public static func <= (lhs: Self, rhs: Self) -> Self { .binary(.lte, lhs, rhs) }
    public static func > (lhs: Self, rhs: Self) -> Self { .binary(.gt, lhs, rhs) }
    public static func >= (lhs: Self, rhs: Self) -> Self { .binary(.gte, lhs, rhs) }
    public static func && (lhs: Self, rhs: Self) -> Self { .binary(.and, lhs, rhs) }
    public static func || (lhs: Self, rhs: Self) -> Self { .binary(.or, lhs, rhs) }
    public static prefix func ! (value: Self) -> Self { .not(value) }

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
