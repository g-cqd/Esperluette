internal import Ampersand

/// Server-only record. Does NOT conform to ``ClientProjection``, so `internalAuditNote` can never
/// accidentally cross into ``NormalizedEntityGraph``.
struct InternalTaskRecord: Sendable {
    let id: String
    var title: String
    var status: String
    let internalAuditNote: String

    func toClientProjection() -> TaskProjection {
        TaskProjection(id: id, title: title, status: status)
    }
}

/// Client-safe DTO permitted inside ``NormalizedEntityGraph`` and JSON responses.
struct TaskProjection: ClientProjection, Hashable {
    static var entityTypeName: String { "Task" }
    var entityID: String { id }

    let id: String
    let title: String
    let status: String
}

/// Unforgeable permission required to create or toggle tasks on the server.
enum ManageTasksCapability: Capability {
    static var capabilityName: String { "tasks.manage" }
}

struct CreateTaskRequest: Decodable, Sendable {
    let title: String
}

struct ToggleTaskRequest: Decodable, Sendable {
    let id: String
}

struct BoardSnapshotResponse: Encodable, Sendable {
    let tasks: [TaskProjection]
    let openCount: Int
    let doneCount: Int
}

/// Authoritative in-memory task store guarded by `Authorized<ManageTasksCapability>`.
actor TaskBoardStore {
    private var records: [InternalTaskRecord]
    private var nextNumber: Int
    private var cachedSnapshot: BoardSnapshotResponse
    private var version: UInt64 = 1

    init() {
        let initial = [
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
                title: "Update task rows with keyed LiveList instead of innerHTML",
                status: "OPEN",
                internalAuditNote: "Must preserve focus on active inputs"
            )
        ]
        self.records = initial
        self.nextNumber = 104
        self.cachedSnapshot = Self.buildSnapshot(initial)
    }

    func snapshot() -> BoardSnapshotResponse {
        cachedSnapshot
    }

    func versionedSnapshot() -> (version: UInt64, snapshot: BoardSnapshotResponse) {
        (version, cachedSnapshot)
    }

    func createTask(title: String, auth _: Authorized<ManageTasksCapability>) -> BoardSnapshotResponse {
        let trimmed = String(title.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        guard !trimmed.isEmpty else { return cachedSnapshot }
        let record = InternalTaskRecord(
            id: "T-\(nextNumber)",
            title: trimmed,
            status: "OPEN",
            internalAuditNote: "Created via authorized API"
        )
        nextNumber += 1
        records.insert(record, at: 0)
        cachedSnapshot = Self.buildSnapshot(records)
        version &+= 1
        return cachedSnapshot
    }

    func toggleTask(id: String, auth _: Authorized<ManageTasksCapability>) -> BoardSnapshotResponse {
        if let idx = records.firstIndex(where: { $0.id == id }) {
            records[idx].status = records[idx].status == "DONE" ? "OPEN" : "DONE"
            cachedSnapshot = Self.buildSnapshot(records)
            version &+= 1
        }
        return cachedSnapshot
    }

    private static func buildSnapshot(_ records: [InternalTaskRecord]) -> BoardSnapshotResponse {
        let items = records.map { $0.toClientProjection() }
        let done = items.filter { $0.status == "DONE" }.count
        return BoardSnapshotResponse(tasks: items, openCount: items.count - done, doneCount: done)
    }
}
