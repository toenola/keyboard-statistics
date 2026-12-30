import CoreGraphics
import Foundation

public struct Comparison: Sendable {
    public let current: Int
    public let previous: Int
    public var change: Double { Double(current - previous) / Double(previous) }
}

public struct Report: Sendable {
    public let period: Period
    public let total: Int
    public let keyCounts: [Int: Int]
    /// Counts aligned with period.buckets, including empty hours, days or months.
    public let distribution: [Int]
    public let shortcuts: [(press: Press, count: Int)]
    public let apps: [(app: AppIdentity, count: Int)]
    public let comparison: Comparison?
    public let hasData: Bool
    fileprivate let byKey: [Int: [String: Int]]

    public func distribution(for codes: [Int]) -> [Int] {
        period.buckets.map { bucket in
            codes.reduce(0) { $0 + (byKey[$1]?[bucket] ?? 0) }
        }
    }
}

extension StatsStore {
    private func firstHour(pending: Counts) throws -> LocalHour? {
        var first = pending.rows.keys.map(\.time).min()
        try Statement(db, "SELECT day, hour FROM key_counts ORDER BY day, hour LIMIT 1").run {
            let saved = LocalHour(day: $0.text(0), hour: $0.int(1))
            first = min(saved, first ?? saved)
        }
        return first
    }

    /// The selected key (or both sides of a modifier) affects only keyCounts and distribution.
    public func report(_ range: StatsRange, offset: Int = 0, now: Date = Date(),
                       appID: String? = nil, keyCodes: Set<Int>? = nil,
                       pending: Counts = Counts()) throws -> Report? {
        let first = try firstHour(pending: pending)
        guard let period = Period(range, offset: offset, now: now, first: first) else { return nil }
        let days = period.startDay...period.endDay
        let appFilter = appID == nil ? "" : " AND app=?"
        let appParams = appID.map { [Parameter.text($0)] } ?? []
        let params = [Parameter.text(days.lowerBound), .text(days.upperBound)] + appParams
        var byKey: [Int: [String: Int]] = [:]
        var keys: [Int: Int] = [:]
        var distribution: [String: Int] = [:]
        var apps: [String: Int] = [:]
        var names: [String: String] = [:]
        var shortcuts: [Press: Int] = [:]

        func add(_ code: Int, _ bucket: String, _ app: String, _ count: Int) {
            apps[app, default: 0] += count
            if keyCodes?.contains(code) ?? true {
                keys[code, default: 0] += count
                distribution[bucket, default: 0] += count
                byKey[code, default: [:]][bucket, default: 0] += count
            }
        }
        try Statement(db, """
            SELECT code, \(range.grouping) AS bucket, app, SUM(count), apps.name
            FROM key_counts JOIN apps ON apps.id=app
            WHERE day BETWEEN ? AND ?\(appFilter)
            GROUP BY code, bucket, app
            """).run(params) {
                add($0.int(0), $0.text(1), $0.text(2), $0.int(3))
                names[$0.text(2)] = $0.text(4)
            }
        try Statement(db, """
            SELECT code, modifiers, SUM(count) FROM shortcuts
            WHERE day BETWEEN ? AND ?\(appFilter)
            GROUP BY code, modifiers
            """).run(params) {
                let press = Press(code: $0.int(0), modifiers: CGEventFlags(rawValue: UInt64($0.int(1))))
                shortcuts[press] = $0.int(2)
            }
        for (dimension, count) in pending.rows where days.contains(dimension.time.day) {
            guard appID == nil || dimension.appID == appID else { continue }
            if dimension.press.modifiers.isEmpty {
                add(dimension.press.code, range.bucket(dimension.time), dimension.appID, count)
                names[dimension.appID] = pending.apps[dimension.appID]
            } else {
                shortcuts[dimension.press, default: 0] += count
            }
        }

        func total(_ hours: Range<LocalHour>) throws -> Int {
            let start = hours.lowerBound, end = hours.upperBound
            var sum = 0
            try Statement(db, """
                SELECT SUM(count) FROM key_counts
                WHERE (day, hour) >= (?, ?) AND (day, hour) < (?, ?)\(appFilter)
                """).run([.text(start.day), .integer(start.hour), .text(end.day), .integer(end.hour)] + appParams) {
                    sum = $0.int(0)
                }
            for (dimension, count) in pending.rows where hours.contains(dimension.time) {
                if dimension.press.modifiers.isEmpty && (appID == nil || dimension.appID == appID) {
                    sum += count
                }
            }
            return sum
        }
        var comparison: Comparison?
        if let prior = period.previous {
            let previous = try total(prior)
            if previous > 0 {
                comparison = try Comparison(current: total(period.current), previous: previous)
            }
        }
        let rankedApps = apps.map { (app: AppIdentity(id: $0.key, name: names[$0.key]!), count: $0.value) }
            .sorted { (-$0.count, $0.app.id) < (-$1.count, $1.app.id) }
        let rankedShortcuts = shortcuts.map { (press: $0.key, count: $0.value) }
            .sorted {
                (-$0.count, $0.press.code, $0.press.modifiers.rawValue) <
                (-$1.count, $1.press.code, $1.press.modifiers.rawValue)
            }
        return Report(period: period, total: apps.values.reduce(0, +), keyCounts: keys,
                      distribution: period.buckets.map { distribution[$0, default: 0] },
                      shortcuts: rankedShortcuts, apps: rankedApps, comparison: comparison,
                      hasData: first != nil, byKey: byKey)
    }
}

extension StatsStore {
    /// Keep other apps available in the menu while filtering the visible report.
    public func appList(in period: Period, pending: Counts) throws -> [AppIdentity] {
        var names: [String: String] = [:]
        try Statement(db, """
            SELECT DISTINCT app, name FROM key_counts JOIN apps ON apps.id=app
            WHERE day BETWEEN ? AND ?
            """).run([.text(period.startDay), .text(period.endDay)]) {
                names[$0.text(0)] = $0.text(1)
            }
        for row in pending.rows.keys where (period.startDay...period.endDay).contains(row.time.day) {
            names[row.appID] = pending.apps[row.appID]
        }
        return names.map { AppIdentity(id: $0.key, name: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
