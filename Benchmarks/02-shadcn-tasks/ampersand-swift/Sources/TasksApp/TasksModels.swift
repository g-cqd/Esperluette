internal import AemiJSON
internal import Ampersand
internal import Foundation

/// Server-only task record with private metadata (never conforms to `ClientProjection`).
struct InternalTask: Sendable {
    var id: String
    var title: String
    var status: String
    var label: String
    var priority: String
    var internalAuditOwner: String

    func toProjection() -> TaskProjection {
        TaskProjection(id: id, title: title, status: status, label: label, priority: priority)
    }
}

/// Client-safe task projection matching the exact upstream `shadcn/ui` `tasks.json` schema.
struct TaskProjection: ClientProjection, Codable, Hashable {
    static var entityTypeName: String { "Task" }
    var entityID: String { id }

    let id: String
    let title: String
    let status: String
    let label: String
    let priority: String
}

enum ManageTasksCapability: Capability {
    static var capabilityName: String { "tasks.manage" }
}

struct CreateTaskPayload: Decodable, Sendable {
    let title: String
    let label: String
    let status: String
    let priority: String
}

struct MutateTaskIDPayload: Decodable, Sendable {
    let id: String
}

struct TasksListResponse: Encodable, Sendable {
    let tasks: [TaskProjection]
}

/// In-memory task store seeded directly from the exact upstream `shadcn/ui` `tasks.json` (100 tasks).
actor TasksStore {
    private var records: [InternalTask]
    private var cachedProjections: [TaskProjection]
    private var cachedFrozen: FrozenEntityGraph
    private var version: UInt64 = 1
    private var nextSeq: Int = 9001

    init(tasksJSONPath: String) throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: tasksJSONPath))
        let decoded = try AemiJSON.JSONDecoder().decode([TaskProjection].self, from: Array(data))
        self.records = decoded.map {
            InternalTask(
                id: $0.id,
                title: $0.title,
                status: $0.status,
                label: $0.label,
                priority: $0.priority,
                internalAuditOwner: "internal-ops-\($0.id)"
            )
        }
        self.cachedProjections = decoded
        self.cachedFrozen = try Self.buildFrozen(decoded)
    }

    func snapshot() -> (version: UInt64, tasks: [TaskProjection], frozen: FrozenEntityGraph) {
        (version, cachedProjections, cachedFrozen)
    }

    func allTasks() -> [TaskProjection] { cachedProjections }

    func create(_ payload: CreateTaskPayload, auth _: Authorized<ManageTasksCapability>) -> [TaskProjection] {
        let trimmed = payload.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return cachedProjections }
        let rec = InternalTask(
            id: "TASK-\(nextSeq)",
            title: trimmed,
            status: payload.status,
            label: payload.label,
            priority: payload.priority,
            internalAuditOwner: "created-api"
        )
        nextSeq += 1
        records.insert(rec, at: 0)
        refreshCache()
        return cachedProjections
    }

    func copy(id: String, auth _: Authorized<ManageTasksCapability>) -> [TaskProjection] {
        guard let orig = records.first(where: { $0.id == id }) else { return cachedProjections }
        var dup = orig
        dup.id = "TASK-\(nextSeq)"
        nextSeq += 1
        records.insert(dup, at: 0)
        refreshCache()
        return cachedProjections
    }

    func toggleDone(id: String, auth _: Authorized<ManageTasksCapability>) -> [TaskProjection] {
        if let idx = records.firstIndex(where: { $0.id == id }) {
            records[idx].status = records[idx].status == "done" ? "todo" : "done"
            refreshCache()
        }
        return cachedProjections
    }

    func delete(id: String, auth _: Authorized<ManageTasksCapability>) -> [TaskProjection] {
        records.removeAll { $0.id == id }
        refreshCache()
        return cachedProjections
    }

    private func refreshCache() {
        cachedProjections = records.map { $0.toProjection() }
        if let g = try? Self.buildFrozen(cachedProjections) {
            cachedFrozen = g
        }
        version &+= 1
    }

    private static func buildFrozen(_ tasks: [TaskProjection]) throws -> FrozenEntityGraph {
        var g = NormalizedEntityGraph()
        try g.setRoot("tasks", value: tasks)
        return g.freeze()
    }
}
