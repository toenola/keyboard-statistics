import Foundation

public enum StatsRange: Sendable {
    case day, week, month, all

    var grouping: String {
        switch self {
        case .day: "hour"
        case .week, .month: "day"
        case .all: "substr(day, 1, 7)"
        }
    }

    func bucket(_ time: LocalHour) -> String {
        switch self {
        case .day: String(time.hour)
        case .week, .month: time.day
        case .all: String(time.day.prefix(7))
        }
    }
}

public struct Period: Sendable {
    public let startDay: String
    public let endDay: String
    public let canGoBack: Bool
    public let canGoForward: Bool
    public let buckets: [String]

    let previous: Range<LocalHour>?
    let current: Range<LocalHour>

    // Offset 0 contains now. Negative offsets step back by one entire period at a time.
    init?(_ range: StatsRange, offset: Int, now: Date, first: LocalHour?) {
        guard offset <= 0, range != .all || offset == 0 else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: now)
        func add(_ count: Int, _ unit: Calendar.Component, to date: Date) -> Date {
            calendar.date(byAdding: unit, value: count, to: date)!
        }
        let todayLabel = LocalHour(today).day
        let firstDay = min(first?.day ?? todayLabel, todayLabel)
        let start: Date
        let end: Date // exclusive
        let prior: Date?
        switch range {
        case .day, .week:
            let days = range == .day ? 1 : 7
            end = add(1 + days * offset, .day, to: today)
            start = add(-days, .day, to: end)
            prior = add(-days, .day, to: start)
        case .month:
            let thisMonth = calendar.dateInterval(of: .month, for: today)!.start
            start = add(offset, .month, to: thisMonth)
            end = offset == 0 ? add(1, .day, to: today) : add(1, .month, to: start)
            prior = add(-1, .month, to: start)
        case .all:
            let parts = firstDay.split(separator: "-").map { Int($0)! }
            start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
            end = add(1, .day, to: today)
            prior = nil
        }
        guard firstDay < LocalHour(end).day else { return nil }
        startDay = LocalHour(start).day
        endDay = LocalHour(add(-1, .day, to: end)).day
        canGoBack = range != .all && firstDay < startDay
        canGoForward = offset < 0

        if range == .day {
            buckets = (0..<24).map(String.init)
        } else {
            let step: Calendar.Component = range == .all ? .month : .day
            var date = calendar.dateInterval(of: step, for: start)!.start
            var labels: [String] = []
            while date < end {
                labels.append(range.bucket(LocalHour(date)))
                date = add(1, step, to: date)
            }
            buckets = labels
        }

        let cutoff = offset == 0 ? LocalHour(now) : LocalHour(end)
        current = LocalHour(start)..<cutoff
        guard let prior, let first, first <= LocalHour(prior) else {
            previous = nil
            return
        }
        var priorEnd = LocalHour(start)
        if offset == 0 {
            // Compare local calendar days and complete hours, capped at the end of the previous month.
            let days = calendar.dateComponents([.day], from: start, to: today).day!
            let day = LocalHour(add(days, .day, to: prior)).day
            priorEnd = min(priorEnd, LocalHour(day: day, hour: cutoff.hour))
        }
        previous = LocalHour(prior)..<priorEnd
    }
}
