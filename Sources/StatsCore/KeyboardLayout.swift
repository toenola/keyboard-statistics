import Foundation

package struct KeyCap: Decodable, Sendable {
    package let code: Int
    let x: Double
    let y: Double
    package let width: Double
    package let rotation: Double

    private enum CodingKeys: String, CodingKey {
        case code, x, y, width = "w", rotation = "r"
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

package struct KeyboardLayout: Decodable, Sendable {
    package let name: String
    package let devices: [String]
    package let keys: [KeyCap]
    package let bounds: CGRect
    package let codes: [String: [Int]]
    package let repeated: Set<String>

    private enum CodingKeys: String, CodingKey { case name, devices, keys }

    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        name = try fields.decode(String.self, forKey: .name)
        devices = try fields.decode([String].self, forKey: .devices)
        keys = try fields.decode([KeyCap].self, forKey: .keys)
        var rect = CGRect.null
        var codes: [String: [Int]] = [:]
        var repeated: Set<String> = []
        for key in keys {
            if codes.updateValue(key.codes, forKey: key.label) != nil { repeated.insert(key.label) }
            for x in [0, key.width] {
                for y in [0.0, 1] {
                    rect = rect.union(CGRect(origin: key.point(x, y), size: .zero))
                }
            }
        }
        self.bounds = rect
        self.codes = codes
        self.repeated = repeated
    }

    package static func load(from directory: URL) throws -> [KeyboardLayout] {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return try files.filter { $0.pathExtension == "json" }.map {
            try JSONDecoder().decode(KeyboardLayout.self, from: Data(contentsOf: $0))
        }
    }

    /// Connected IDs are ordered from oldest to newest.
    package static func select(from layouts: [KeyboardLayout], connected: [String]) -> KeyboardLayout {
        for id in connected.reversed() {
            if let match = layouts.first(where: { $0.devices.contains(id) }) { return match }
        }
        return layouts.first { $0.devices.isEmpty }!
    }
}
