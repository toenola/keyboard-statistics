import Foundation
import SQLite3

enum StoreError: Error { case database }

enum Parameter {
    case text(String)
    case integer(Int)
}

final class Statement {
    let pointer: OpaquePointer

    init(_ db: OpaquePointer, _ sql: String) throws {
        var result: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &result, nil) == SQLITE_OK, let result else {
            throw StoreError.database
        }
        pointer = result
    }

    deinit { sqlite3_finalize(pointer) }

    func run(_ parameters: [Parameter] = [], row: (Statement) -> Void = { _ in }) throws {
        defer { sqlite3_reset(pointer) }
        for (index, parameter) in parameters.enumerated() {
            let position = Int32(index + 1)
            let status: Int32
            switch parameter {
            case .integer(let value):
                status = sqlite3_bind_int64(pointer, position, Int64(value))
            case .text(let value):
                status = sqlite3_bind_text(pointer, position, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            guard status == SQLITE_OK else { throw StoreError.database }
        }
        while true {
            switch sqlite3_step(pointer) {
            case SQLITE_ROW: row(self)
            case SQLITE_DONE: return
            default: throw StoreError.database
            }
        }
    }

    func text(_ index: Int32) -> String { String(cString: sqlite3_column_text(pointer, index)) }
    func int(_ index: Int32) -> Int { Int(sqlite3_column_int64(pointer, index)) }
}

public final class StatsStore {
    let db: OpaquePointer

    public init(directory: URL) throws {
        let files = FileManager.default
        let path = directory.appendingPathComponent("stats.sqlite").path
        try files.createDirectory(at: directory, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        var handle: OpaquePointer?
        guard sqlite3_open(path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw StoreError.database
        }
        db = handle
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        try execute("""
            PRAGMA secure_delete=ON;
            CREATE TABLE IF NOT EXISTS apps (
                id TEXT PRIMARY KEY, name TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS key_counts (
                day TEXT NOT NULL, hour INTEGER NOT NULL, app TEXT NOT NULL,
                code INTEGER NOT NULL, count INTEGER NOT NULL,
                PRIMARY KEY(day, hour, app, code)
            ) WITHOUT ROWID;
            CREATE TABLE IF NOT EXISTS shortcuts (
                day TEXT NOT NULL, hour INTEGER NOT NULL, app TEXT NOT NULL,
                code INTEGER NOT NULL, modifiers INTEGER NOT NULL, count INTEGER NOT NULL,
                PRIMARY KEY(day, hour, app, code, modifiers)
            ) WITHOUT ROWID;
            """)
    }

    deinit { sqlite3_close(db) }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw StoreError.database }
    }

    public func clear() throws {
        do {
            try execute("BEGIN; DELETE FROM shortcuts; DELETE FROM key_counts; DELETE FROM apps; COMMIT;")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
        try execute("VACUUM")
    }

    package func write(_ batch: Counts) throws {
        let app = try Statement(db, "INSERT INTO apps VALUES (?, ?) ON CONFLICT DO UPDATE SET name=excluded.name")
        let key = try Statement(db, """
            INSERT INTO key_counts VALUES (?, ?, ?, ?, ?)
            ON CONFLICT DO UPDATE SET count=count+excluded.count
            """)
        let shortcut = try Statement(db, """
            INSERT INTO shortcuts VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT DO UPDATE SET count=count+excluded.count
            """)
        try execute("BEGIN")
        do {
            for (id, name) in batch.apps {
                try app.run([.text(id), .text(name)])
            }
            for (dimension, count) in batch.rows {
                let press = dimension.press
                var values: [Parameter] = [.text(dimension.time.day), .integer(dimension.time.hour),
                                           .text(dimension.appID), .integer(press.code)]
                if press.modifiers.isEmpty {
                    try key.run(values + [.integer(count)])
                } else {
                    values.append(.integer(Int(press.modifiers.rawValue)))
                    try shortcut.run(values + [.integer(count)])
                }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    public func total(on day: String) throws -> Int {
        var result = 0
        try Statement(db, "SELECT SUM(count) FROM key_counts WHERE day=?").run([.text(day)]) {
            result = $0.int(0)
        }
        return result
    }
}
