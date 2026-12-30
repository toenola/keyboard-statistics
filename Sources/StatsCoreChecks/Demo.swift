import CoreGraphics
import Foundation
import StatsCore

func seedDemo(in directory: URL) throws {
    let store = try StatsStore(directory: directory)
    let apps: [(AppIdentity, Double, Set<Int>)] = [
        (AppIdentity(id: "com.microsoft.VSCode", name: "Visual Studio Code"), 0.46, [41, 33, 30, 48, 51]),
        (AppIdentity(id: "com.apple.Safari", name: "Safari"), 0.25, [49, 48, 125, 126]),
        (AppIdentity(id: "com.apple.Terminal", name: "终端"), 0.17, [36, 59, 126, 27]),
        (AppIdentity(id: "com.apple.Notes", name: "备忘录"), 0.12, [49, 43, 47, 36]),
    ]
    let weights: [Int: Double] = [
        49: 98, 51: 71, 36: 44, 55: 42, 54: 10, 56: 27, 60: 11, 59: 15, 62: 2, 58: 7, 61: 2,
        48: 21, 53: 16, 57: 6, 116: 2, 121: 3, 45: 62, 14: 59, 34: 54, 0: 52, 31: 50,
        17: 47, 1: 43, 15: 40, 37: 36, 4: 34, 2: 31, 8: 29, 32: 27, 46: 25, 13: 23,
        3: 21, 16: 20, 5: 18, 35: 17, 11: 16, 9: 14, 40: 13, 38: 12, 7: 9, 12: 8, 6: 7,
        123: 10, 124: 9, 125: 8, 126: 7, 96: 4, 103: 1,
    ]
    let shortcuts: [(Int, CGEventFlags, Double)] = [
        (8, .maskCommand, 4), (9, .maskCommand, 3.8), (48, .maskCommand, 3),
        (1, .maskCommand, 2.7), (6, .maskCommand, 2.2), (8, .maskControl, 1.7),
        (13, .maskCommand, 1.4), (17, .maskCommand, 1.3), (0, .maskCommand, 1.2),
        (3, .maskCommand, 1.1), (6, [.maskCommand, .maskShift], 0.9),
        (21, [.maskCommand, .maskShift], 0.6), (51, .maskAlternate, 0.8),
        (18, .maskShift, 4.2), (48, .maskShift, 1.6), (123, .maskShift, 1.3),
    ]
    let hours: [Double] = [0.06, 0, 0, 0, 0, 0, 0, 0.1, 0.5, 1.5, 2.4, 2.2,
                           0.9, 0.8, 1.9, 2.5, 2.6, 2.1, 1.2, 0.8, 1.1, 1.4, 0.9, 0.4]
    let calendar = Calendar(identifier: .gregorian)
    let now = Date()
    let today = calendar.startOfDay(for: now)
    for offset in -69...0 {
        let day = calendar.date(byAdding: .day, value: offset, to: today)!
        let activity = (calendar.isDateInWeekend(day) ? 0.24 : 0.54) * Double.random(in: 0.75...1.25)
        var batch = Counts()
        for (hour, weight) in hours.enumerated() where weight > 0 {
            let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
            guard date <= now else { continue }
            let time = LocalHour(date)
            for (app, share, frequent) in apps {
                let scale = activity * weight * share * Double.random(in: 0.7...1.3)
                func add(_ press: Press, _ frequency: Double) {
                    let expected = scale * frequency * Double.random(in: 0.7...1.3)
                    let count = Int(expected + Double.random(in: 0..<1))
                    if count > 0 { batch.add(press, at: time, app: app, count: count) }
                }
                for code in Keys.labels.keys where code < 63 || weights[code] != nil {
                    add(Press(code: code), (weights[code] ?? 5) * (frequent.contains(code) ? 2 : 1))
                }
                for (code, flags, frequency) in shortcuts {
                    add(Press(code: code, modifiers: flags), frequency)
                }
            }
        }
        try store.write(batch)
    }
}
