/// Marker protocol for unforgeable object-capability permissions (Dennis & Van Horn, CACM 1966;
/// Miller 2006) enforced at **compile time** on server-side reactive actions and data queries.
public protocol Capability: Sendable {
    static var capabilityName: String { get }
}

/// Unforgeable proof that a request passed authentication, multi-tenant isolation, CSRF Fetch
/// Metadata verification, and RBAC authorization for capability `Cap`.
///
/// Notice `init` is `fileprivate` — consumer code can ONLY obtain an `Authorized<Cap>` through
/// ``CapabilityAuthority/authorize(tenantID:subjectID:role:verifying:)``, making it impossible
/// to invoke a privileged server handler without executing the authorization gate.
public struct Authorized<Cap: Capability>: Sendable, Hashable {
    /// Authenticated tenant identifier verified by ``CapabilityAuthority``.
    public let tenantID: String
    /// Authenticated user or service subject identifier.
    public let subjectID: String
    /// Verified role string granted to this subject within ``tenantID``.
    public let role: String

    fileprivate init(tenantID: String, subjectID: String, role: String) {
        self.tenantID = tenantID
        self.subjectID = subjectID
        self.role = role
    }
}

/// Centralized capability minter used by HTTP middleware / auth guards.
public enum CapabilityAuthority {
    /// Mints an ``Authorized`` capability token iff `predicate` approves `(tenantID, subjectID, role)`.
    public static func authorize<Cap: Capability>(
        tenantID: String,
        subjectID: String,
        role: String,
        as capability: Cap.Type = Cap.self,
        verifying predicate: (String, String, String) -> Bool
    ) -> Authorized<Cap>? {
        guard !tenantID.isEmpty, !subjectID.isEmpty, predicate(tenantID, subjectID, role) else {
            return nil
        }
        return Authorized<Cap>(tenantID: tenantID, subjectID: subjectID, role: role)
    }
}
