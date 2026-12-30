import CoreGraphics
import IOKit.hidsystem

public enum Keys {
    // Labels follow the physical ANSI keys, independent of the active input method.
    public static let labels: [Int: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        10: "§", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[",
        34: "I", 35: "P", 36: "⏎", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space",
        50: "`", 51: "⌫", 53: "Esc", 54: "⌘", 55: "⌘", 56: "⇧", 57: "Caps", 58: "⌥",
        59: "⌃", 60: "⇧", 61: "⌥", 62: "⌃", 63: "Fn", 64: "F17", 65: "Num .",
        67: "Num *", 69: "Num +", 71: "Clear", 72: "音量+", 73: "音量-", 74: "静音",
        75: "Num /", 76: "Num ⏎", 78: "Num -", 79: "F18", 80: "F19", 81: "Num =",
        82: "Num 0", 83: "Num 1", 84: "Num 2", 85: "Num 3", 86: "Num 4", 87: "Num 5",
        88: "Num 6", 89: "Num 7", 90: "F20", 91: "Num 8", 92: "Num 9", 93: "¥",
        94: "_", 95: "Num ,", 96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8",
        101: "F9", 102: "英数", 103: "F11", 104: "かな", 105: "F13", 106: "F16",
        107: "F14", 109: "F10", 110: "菜单", 111: "F12", 113: "F15", 114: "Ins",
        115: "Home", 116: "PgUp", 117: "⌦", 118: "F4", 119: "End", 120: "F2",
        121: "PgDn", 122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑",
    ]

    private static let sideMasks: [Int: UInt64] = [
        54: UInt64(NX_DEVICERCMDKEYMASK), 55: UInt64(NX_DEVICELCMDKEYMASK),
        56: UInt64(NX_DEVICELSHIFTKEYMASK), 60: UInt64(NX_DEVICERSHIFTKEYMASK),
        58: UInt64(NX_DEVICELALTKEYMASK), 61: UInt64(NX_DEVICERALTKEYMASK),
        59: UInt64(NX_DEVICELCTLKEYMASK), 62: UInt64(NX_DEVICERCTLKEYMASK),
    ]

    public enum Event {
        case keyDown(isRepeat: Bool)
        case flagsChanged
    }

    public static func press(_ event: Event, code: Int, flags: CGEventFlags) -> Press? {
        guard code != 63, code != 179 else { return nil }
        switch event {
        case .keyDown(let isRepeat):
            guard !isRepeat else { return nil }
            let modifiers = flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
            if modifiers == .maskShift, let label = labels[code],
               label.count == 1, ("A"..."Z").contains(label) {
                return Press(code: code)
            }
            return Press(code: code, modifiers: modifiers)
        case .flagsChanged:
            // Caps Lock toggles on each press, including when the lock turns off.
            if code != 57 {
                guard let mask = sideMasks[code], flags.rawValue & mask != 0 else { return nil }
            }
            return Press(code: code, modifiers: [])
        }
    }
}

public struct Press: Hashable, Sendable {
    public let code: Int
    public let modifiers: CGEventFlags

    public func hash(into hasher: inout Hasher) {
        hasher.combine(code)
        hasher.combine(modifiers.rawValue)
    }

    package init(code: Int, modifiers: CGEventFlags = []) {
        self.code = code
        self.modifiers = modifiers
    }
}
