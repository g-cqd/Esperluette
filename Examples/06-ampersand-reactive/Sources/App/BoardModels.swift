internal import Ampersand

/// Internal server-only record. Intentionally does NOT conform to ``ClientProjection``, so the
/// Swift compiler rejects any attempt to embed `internalAuditNote` into ``NormalizedEntityGraph``.
struct InternalTaskRecord: Sendable {
    let id: String
    var title: String
    var status: String
    let internalAuditNote: String

    func toClientProjection() -> TaskProjection {
        TaskProjection(id: id, title: title, status: status)
    }
}

/// Explicitly projected, client-safe DTO permitted to cross the server→browser boundary.
struct TaskProjection: ClientProjection, Hashable {
    static var entityTypeName: String { "Task" }
    var entityID: String { id }

    let id: String
    let title: String
    let status: String
}

/// Unforgeable object-capability required to create or toggle tasks on the server.
enum ManageTasksCapability: Capability {
    static var capabilityName: String { "tasks.manage" }
}

/// Incoming JSON payload for `POST /api/tasks`.
struct CreateTaskRequest: Decodable, Sendable {
    let title: String
}

/// Incoming JSON payload for `POST /api/tasks/toggle`.
struct ToggleTaskRequest: Decodable, Sendable {
    let id: String
}

/// JSON snapshot returned by `/api/tasks*` endpoints.
struct BoardSnapshotResponse: Encodable, Sendable {
    let tasks: [TaskProjection]
    let openCount: Int
    let doneCount: Int
}

/// Actor holding authoritative server task state behind capability-gated methods.
actor TaskBoardStore {
    private var records: [InternalTaskRecord]
    private var nextNumber: Int

    init() {
        self.records = [
            InternalTaskRecord(
                id: "T-101",
                title: "Verify CSP and Trusted Types headers",
                status: "DONE",
                internalAuditNote: "Signed off by security review #44"
            ),
            InternalTaskRecord(
                id: "T-102",
                title: "Stream async status summary without blocking TTFB",
                status: "OPEN",
                internalAuditNote: "Internal SLA budget: < 10 ms shell flush"
            ),
            InternalTaskRecord(
                id: "T-103",
                title: "Reconcile task rows with Keyed LIS instead of innerHTML",
                status: "OPEN",
                internalAuditNote: "Must preserve focus on active inputs"
            )
        ]
        self.nextNumber = 104
    }

    func snapshot() -> BoardSnapshotResponse {
        let items = records.map { $0.toClientProjection() }
        let done = items.filter { $0.status == "DONE" }.count
        return BoardSnapshotResponse(tasks: items, openCount: items.count - done, doneCount: done)
    }

    /// Requires an unforgeable `Authorized<ManageTasksCapability>` proof minted by `CapabilityAuthority`.
    func createTask(title: String, auth _: Authorized<ManageTasksCapability>) -> BoardSnapshotResponse {
        let trimmed = String(title.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        guard !trimmed.isEmpty else { return snapshot() }
        let record = InternalTaskRecord(
            id: "T-\(nextNumber)",
            title: trimmed,
            status: "OPEN",
            internalAuditNote: "Created via authorized API"
        )
        nextNumber += 1
        records.insert(record, at: 0)
        return snapshot()
    }

    func toggleTask(id: String, auth _: Authorized<ManageTasksCapability>) -> BoardSnapshotResponse {
        if let idx = records.firstIndex(where: { $0.id == id }) {
            records[idx].status = records[idx].status == "DONE" ? "OPEN" : "DONE"
        }
        return snapshot()
    }
}
