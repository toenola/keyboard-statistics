import Foundation
import StatsCore

struct KeyCap {
    let codes: [Int]
    let x: Double
    let y: Double
    let width: Double
    let rotation: Double

    var label: String { Keys.labels[codes[0]]! }

    func point(_ dx: Double = 0, _ dy: Double = 0) -> CGPoint {
        CGPoint(x: x + dx, y: y + dy).applying(.init(rotationAngle: rotation * .pi / 180))
    }
}

struct KeyboardLayout {
    let keys: [KeyCap]
    let bounds: CGRect
    let codes: [String: [Int]]
    let repeated: Set<String>

    init(_ keys: [KeyCap]) {
        self.keys = keys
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

    static let alice: KeyboardLayout = {
        var keys: [KeyCap] = []
        let modifiers = [55: [55, 54], 56: [56, 60], 58: [58, 61], 59: [59, 62]]
        func add(_ code: Int, _ x: Double, _ y: Double, _ width: Double = 1, _ rotation: Double = 0) {
            keys.append(KeyCap(codes: modifiers[code] ?? [code], x: x, y: y, width: width, rotation: rotation))
        }
        func row(_ codes: [Int], _ x: Double, _ y: Double, _ rotation: Double) {
            for (i, code) in codes.enumerated() { add(code, x + Double(i), y, 1, rotation) }
        }

        for (i, code) in [53, 116, 121].enumerated() {
            add(code, 0.55 - tan(12 * .pi / 180) * Double(i), 1.15 + Double(i))
        }
        add(50, 1.7, 1.25)
        add(18, 2.7, 1.25)
        add(19, 3.7, 1.2)
        add(48, 1.5, 2.25, 1.5)
        add(12, 3, 2.25)
        add(57, 1.3, 3.25, 1.75)
        add(0, 3.05, 3.25)
        add(56, 1.05, 4.25, 2.25)
        add(6, 3.3, 4.25)
        add(59, 1.05, 5.25, 1.5)

        row([20, 21, 23, 22], 5.05, 0.25, 12)
        row([13, 14, 15, 17], 4.6, 1.25, 12)
        row([1, 2, 3, 5], 4.85, 2.25, 12)
        row([7, 8, 9, 11], 5.3, 3.25, 12)
        add(55, 5.05, 4.3, 1.5, 12)
        add(49, 6.6, 4.25, 2, 12)
        add(58, 8.6, 4.25, 1.25, 12)

        row([26, 28, 25, 29], 8.45, 3.85, -12)
        row([16, 32, 34, 31], 8.05, 4.85, -12)
        row([4, 38, 40, 37], 8.2, 5.85, -12)
        row([11, 45, 46, 43], 7.75, 6.85, -12)
        add(49, 7.75, 7.85, 2.75, -12)
        add(55, 10.55, 7.9, 1.5, -12)

        add(27, 13.15, 1.2)
        add(24, 14.15, 1.25)
        add(51, 15.15, 1.25, 2)
        row([35, 33, 30], 13, 2.2, 0)
        add(42, 16, 2.25, 1.5)
        add(41, 13.4, 3.25)
        add(39, 14.4, 3.25)
        add(36, 15.4, 3.25, 2.25)
        add(47, 13.1, 4.25)
        add(44, 14.1, 4.25)
        add(56, 15.1, 4.25, 1.75)
        add(63, 16.85, 4.25)
        add(59, 16, 5.25, 1.5)
        return KeyboardLayout(keys)
    }()
}

func keyName(_ label: String) -> String {
    ["Space": "空格", "⌫": "删除", "⏎": "回车", "⇧": "Shift",
     "⌘": "Command", "⌥": "Option", "⌃": "Control"][label] ?? label
}

func isLetter(_ label: String) -> Bool {
    label.count == 1 && ("A"..."Z").contains(label)
}
