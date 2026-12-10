/// Compile-time typed fragment identifier (anchor) belonging to a specific ``Page``.
public protocol PageAnchor: RawRepresentable, Sendable, Hashable where RawValue == String {}
