import CoreGraphics
import Foundation
import StatsCore

struct Shortcut {
    let parts: [String]
    let count: Int

    init(_ press: Press, count: Int) {
        let modifiers: [(CGEventFlags, String)] = [
            (.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskCommand, "⌘"), (.maskShift, "⇧"),
        ]
        parts = modifiers.filter { press.modifiers.contains($0.0) }.map(\.1)
            + [Keys.labels[press.code] ?? "#\(press.code)"]
        self.count = count
    }

    var label: String {
        parts.map { $0 == "Space" ? "空格" : $0 }.joined(separator: " ")
    }

    var meaning: String {
        switch parts.joined() {
        case "⌘C": "复制"
        case "⌘V": "粘贴"
        case "⌘X": "剪切"
        case "⌘Z": "撤销"
        case "⌘⇧Z": "重做"
        case "⌘A": "全选"
        case "⌘S": "保存"
        case "⌘F": "查找"
        case "⌘Tab": "切换 App"
        case "⌘W": "关闭窗口"
        case "⌘N": "新建"
        case "⌘⇧3", "⌘⇧4", "⌘⇧5": "截图"
        default: ""
        }
    }
}

struct DashboardData {
    let report: Report
    let range: StatsRange
    let offset: Int
    let selection: String?
    let counts: [String: Int]
    let maximum: Int
    let rank: [String]
    let letters: [String]
    let combos: [Shortcut]
    let related: Set<String>
    let outside: String
    let distribution: [Int]

    init(_ report: Report, layout: KeyboardLayout, range: StatsRange, offset: Int, selection: String?) {
        self.report = report
        self.range = range
        self.offset = offset
        self.selection = selection
        var totals = layout.codes.mapValues { _ in 0 }
        for (code, count) in report.keyCounts {
            totals[Keys.labels[code] ?? "#\(code)", default: 0] += count
        }
        totals.removeValue(forKey: "Fn")
        counts = totals
        maximum = totals.values.max() ?? 0
        rank = totals.keys.sorted { (-totals[$0]!, $0) < (-totals[$1]!, $1) }
        var top = Array(rank.filter { isLetter($0) && totals[$0]! > 0 }.prefix(6))
        if let selection, isLetter(selection), !top.contains(selection) {
            top = Array(top.prefix(5)) + [selection]
        }
        letters = top
        var shortcuts = report.shortcuts.map { Shortcut($0.press, count: $0.count) }
        if let selection { shortcuts = shortcuts.filter { $0.parts.contains(selection) } }
        combos = Array(shortcuts.prefix(6))
        related = selection == nil ? [] : Set(shortcuts.flatMap(\.parts))
        outside = rank.filter { layout.codes[$0] == nil && totals[$0]! > 0 }
            .prefix(6).map { "\($0) \(totals[$0]!.formatted())" }.joined(separator: "　")
        if let selection, let codes = layout.codes[selection] {
            distribution = report.distribution(for: codes)
        } else {
            distribution = report.distribution
        }
    }

    var number: Int { selection.flatMap { counts[$0] } ?? report.total }

    var periodLabel: String {
        let p = report.period
        switch range {
        case .day: return offset == 0 ? "今天" : offset == -1 ? "昨天" : monthDay(p.startDay)
        case .week: return "\(monthDay(p.startDay)) – \(monthDay(p.endDay))"
        case .month: return yearMonth(p.startDay)
        case .all: return "\(yearMonth(p.startDay))至今"
        }
    }

    var subtitle: String {
        if let selection, let index = rank.firstIndex(of: selection), report.total > 0 {
            let share = String(format: "%.1f", Double(number) / Double(report.total) * 100)
            return "排第 \(index + 1)，占全部按键的 \(share)%"
        }
        if range == .all {
            let calendar = Calendar(identifier: .gregorian)
            let days = calendar.dateComponents([.day], from: date(report.period.startDay),
                                                to: date(report.period.endDay)).day! + 1
            let average = Int((Double(report.total) / Double(days)).rounded())
            return "平均每天 \(average.formatted()) 次"
        }
        guard let comparison = report.comparison else { return "" }
        let previous = switch range {
        case .day: offset == 0 ? "昨天同一时间" : "前一天"
        case .week: "前 7 天"
        case .month: offset == 0 ? "上个月同期" : "前一个月"
        case .all: ""
        }
        let delta = Int((comparison.change * 100).rounded())
        return delta == 0 ? "和\(previous)持平" : "比\(previous)\(delta > 0 ? "多" : "少") \(abs(delta))%"
    }

    var chartTitle: String {
        if let selection {
            let suffix = switch range {
            case .day: "时段分布"
            case .week, .month: "每天次数"
            case .all: "每月次数"
            }
            return "\(keyName(selection)) 的\(suffix)"
        }
        switch range {
        case .day: return "一天中的分布"
        case .week, .month: return "每天按键"
        case .all: return "每月按键"
        }
    }

    func chartLabels(_ index: Int) -> (tick: String, tip: String) {
        let bucket = report.period.buckets[index]
        switch range {
        case .day: return (index % 6 == 0 ? "\(index)时" : "", "\(index) 时")
        case .week:
            let weekday = Calendar(identifier: .gregorian).component(.weekday, from: date(bucket))
            return ("周" + String(Array("日一二三四五六")[weekday - 1]), monthDay(bucket))
        case .month: return (index % 7 == 0 ? "\(index + 1)日" : "", monthDay(bucket))
        case .all:
            let month = Int(bucket.suffix(2))!
            let stride = max(1, (distribution.count + 9) / 10)
            return (index % stride == 0 ? "\(month)月" : "", yearMonth(bucket))
        }
    }

    private func monthDay(_ string: String) -> String {
        let parts = string.split(separator: "-")
        return "\(Int(parts[1])!)月\(Int(parts[2])!)日"
    }

    private func yearMonth(_ string: String) -> String {
        let parts = string.split(separator: "-")
        return "\(parts[0])年\(Int(parts[1])!)月"
    }

    private func date(_ string: String) -> Date {
        let parts = string.split(separator: "-").map { Int($0)! }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }
}
