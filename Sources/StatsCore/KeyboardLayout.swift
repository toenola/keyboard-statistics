import Foundation

package struct KeyCap: Decodable, Sendable {
    package let code: Int
    let x: Double
    let y: Double
    package let width: Double
    private let h: Double?
    package var height: Double { h ?? 1 }
    package let rotation: Double

    private enum CodingKeys: String, CodingKey {
        case code, x, y, width = "w", h, rotation = "r"
    }

    package var codes: [Int] {
        switch code {
        case 55: [55, 54]
        case 56: [56, 60]
        case 58: [58, 61]
        case 59: [59, 62]
        default: [code]
        }
    }

    package var label: String { Keys.labels[code]! }

    package func point(_ dx: Double = 0, _ dy: Double = 0) -> CGPoint {
        CGPoint(x: x + dx, y: y + dy).applying(.init(rotationAngle: rotation * .pi / 180))
    }
}

package struct KeyboardLayout: Identifiable, Sendable {
    package let id: String
    package let name: String
    package let devices: [String]
    package let keys: [KeyCap]
    package let bounds: CGRect
    package let codes: [String: [Int]]
    package let copies: [String: Int]

    package init(id: String, data: Data) throws {
        struct Definition: Decodable {
            let name: String
            let devices: [String]
            let keys: [KeyCap]
        }
        let definition = try JSONDecoder().decode(Definition.self, from: data)
        self.init(id: id, name: definition.name, devices: definition.devices, keys: definition.keys)
    }

    init(id: String, name: String, devices: [String], keys: [KeyCap]) {
        self.id = id
        self.name = name
        self.devices = devices
        self.keys = keys
        var rect = CGRect.null
        var codes: [String: [Int]] = [:]
        var copies: [String: Int] = [:]
        for key in keys {
            codes[key.label] = key.codes
            copies[key.label, default: 0] += 1
            for x in [0, key.width] {
                for y in [0, key.height] {
                    rect = rect.union(CGRect(origin: key.point(x, y), size: .zero))
                }
            }
        }
        self.bounds = rect
        self.codes = codes
        self.copies = copies
    }

    package static func load(from directory: URL) throws -> [KeyboardLayout] {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let first = ["owlab-spring", "tkl-87"]
        return try files.filter { $0.pathExtension == "json" }.map {
            try KeyboardLayout(id: $0.deletingPathExtension().lastPathComponent, data: Data(contentsOf: $0))
        }.sorted {
            (first.firstIndex(of: $0.id) ?? first.count, $0.name) <
            (first.firstIndex(of: $1.id) ?? first.count, $1.name)
        }
    }

    /// Connected IDs are ordered from oldest to newest.
    package static func select(from layouts: [KeyboardLayout], connected: [String],
                               manualID: String? = nil, catalog: KeyboardCatalog? = nil) -> KeyboardLayout {
        if let manualID {
            if let layout = layouts.first(where: { $0.id == manualID }) { return layout }
            if let layout = try? catalog?.layout(id: manualID) { return layout }
        }
        for id in connected.reversed() {
            if let match = layouts.first(where: { $0.devices.contains(id) }) { return match }
            if let match = try? catalog?.match(id), let layout = try? catalog?.layout(id: match) {
                return layout
            }
        }
        return layouts.first { $0.id == "tkl-87" }!
    }
}
