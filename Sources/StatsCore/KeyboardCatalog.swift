import Foundation
import SQLite3

package struct KeyboardEntry: Identifiable {
    package let id: String
    package let name: String
    package let vendor: String
}

package final class KeyboardCatalog {
    private let db: OpaquePointer

    package init(url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw StoreError.database
        }
        db = handle
    }

    deinit { sqlite3_close(db) }

    package func entries() throws -> [KeyboardEntry] {
        var result = [KeyboardEntry]()
        try Statement(db, """
            SELECT id,name,vendor FROM keyboards ORDER BY vendor COLLATE NOCASE,name COLLATE NOCASE
            """).run { result.append(KeyboardEntry(id: $0.text(0), name: $0.text(1), vendor: $0.text(2))) }
        return result
    }

    package func match(_ device: String) throws -> String? {
        let pair = device.split(separator: ":")
        guard pair.count == 2, let vid = Int(pair[0], radix: 16), let pid = Int(pair[1], radix: 16)
        else { return nil }
        var id: String?
        try Statement(db, """
            SELECT min(id) FROM keyboards WHERE vid=? AND pid=?
            HAVING min(layout_id)=max(layout_id)
            """).run([.integer(vid), .integer(pid)]) { id = $0.text(0) }
        return id
    }

    package func layout(id: String) throws -> KeyboardLayout? {
        var row: (String, String)?
        try Statement(db, """
            SELECT name,keys FROM keyboards JOIN layouts ON layout_id=layouts.id WHERE keyboards.id=?
            """).run([.text(id)]) { row = ($0.text(0), $0.text(1)) }
        guard let (name, json) = row else { return nil }
        let keys = try JSONDecoder().decode([KeyCap].self, from: Data(json.utf8))
        return KeyboardLayout(id: id, name: name, devices: [], keys: keys)
    }
}
