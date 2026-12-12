internal import Foundation
internal import SQLite3

struct ItemRow: Encodable, Sendable {
    let id: Int64
    let code: String
    let title: String
    let category: String
    let score: Int64
}

/// Real disk-backed SQLite 3 (WAL mode) actor with 10,000 indexed rows for concurrent read/write benchmarks.
actor SQLiteBenchStore {
    private var db: OpaquePointer?

    init(path: String) throws {
        var handle: OpaquePointer?
        guard sqlite3_open(path, &handle) == SQLITE_OK, let handle else {
            throw NSError(domain: "SQLite", code: 1)
        }
        self.db = handle
        Self.exec(handle, "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA temp_store=MEMORY;")
        Self.exec(
            handle,
            """
            CREATE TABLE IF NOT EXISTS items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                code TEXT NOT NULL,
                title TEXT NOT NULL,
                category TEXT NOT NULL,
                score INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_items_cat_score ON items(category, score DESC);
            """
        )
        if Self.countRows(handle) == 0 {
            Self.seed(handle, 10_000)
        }
    }

    isolated deinit {
        if let db { sqlite3_close(db) }
    }

    func query(category: String, limit: Int = 20) -> [ItemRow] {
        guard let db else { return [] }
        let sql = "SELECT id, code, title, category, score FROM items WHERE category = ? ORDER BY score DESC LIMIT ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        _ = category.withCString {
            sqlite3_bind_text(stmt, 1, $0, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        sqlite3_bind_int(stmt, 2, Int32(limit))
        var rows: [ItemRow] = []
        rows.reserveCapacity(limit)
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = sqlite3_column_int64(stmt, 0)
            let code = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            let title = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
            let cat = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
            let score = sqlite3_column_int64(stmt, 4)
            rows.append(ItemRow(id: id, code: code, title: title, category: cat, score: score))
        }
        return rows
    }

    func insert(code: String, title: String, category: String, score: Int64) -> Int64 {
        guard let db else { return 0 }
        let sql = "INSERT INTO items(code, title, category, score) VALUES(?, ?, ?, ?)"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return 0 }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        _ = code.withCString { sqlite3_bind_text(stmt, 1, $0, -1, transient) }
        _ = title.withCString { sqlite3_bind_text(stmt, 2, $0, -1, transient) }
        _ = category.withCString { sqlite3_bind_text(stmt, 3, $0, -1, transient) }
        sqlite3_bind_int64(stmt, 4, score)
        _ = sqlite3_step(stmt)
        return sqlite3_last_insert_rowid(db)
    }

    private static func countRows(_ db: OpaquePointer) -> Int64 {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM items", -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return 0
        }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW ? sqlite3_column_int64(stmt, 0) : 0
    }

    private static func seed(_ db: OpaquePointer, _ n: Int) {
        let cats = ["compute", "storage", "network", "security", "observability"]
        exec(db, "BEGIN TRANSACTION;")
        var stmt: OpaquePointer?
        let sql = "INSERT INTO items(code, title, category, score) VALUES(?, ?, ?, ?)"
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            for i in 1 ... n {
                let code = "ITM-\(i)"
                let title = "Cluster workload record #\(i)"
                let cat = cats[i % cats.count]
                let score = Int64((i * 7919) % 10_000)
                _ = code.withCString { sqlite3_bind_text(stmt, 1, $0, -1, transient) }
                _ = title.withCString { sqlite3_bind_text(stmt, 2, $0, -1, transient) }
                _ = cat.withCString { sqlite3_bind_text(stmt, 3, $0, -1, transient) }
                sqlite3_bind_int64(stmt, 4, score)
                _ = sqlite3_step(stmt)
                sqlite3_reset(stmt)
            }
            sqlite3_finalize(stmt)
        }
        exec(db, "COMMIT;")
    }

    private static func exec(_ db: OpaquePointer, _ sql: String) {
        _ = sqlite3_exec(db, sql, nil, nil, nil)
    }
}
