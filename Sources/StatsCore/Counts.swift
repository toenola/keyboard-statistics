import Foundation
import os

public struct LocalHour: Hashable, Comparable, Sendable {
    public let day: String
    public let hour: Int

    public init(_ date: Date) {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour], from: date)
        day = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        hour = parts.hour!
    }

    init(day: String, hour: Int) {
        self.day = day
        self.hour = hour
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.day, lhs.hour) < (rhs.day, rhs.hour)
    }
}

public struct AppIdentity: Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = id.isEmpty ? "未知应用" : name
    }
}

struct Dimension: Hashable, Sendable {
    let time: LocalHour
    let appID: String
    let press: Press
}

public struct Counts: Sendable {
    var apps: [String: String] = [:]
    var rows: [Dimension: Int] = [:]

    public init() {}
    public var isEmpty: Bool { rows.isEmpty }

    package mutating func add(_ press: Press, at time: LocalHour, app: AppIdentity, count: Int = 1) {
        apps[app.id] = app.name
        rows[Dimension(time: time, appID: app.id, press: Press(code: press.code)), default: 0] += count
        if !press.modifiers.isEmpty {
            rows[Dimension(time: time, appID: app.id, press: press), default: 0] += count
        }
    }

    public func total(on day: String) -> Int {
        rows.reduce(0) { sum, row in
            sum + (row.key.time.day == day && row.key.press.modifiers.isEmpty ? row.value : 0)
        }
    }
}

public final class Counter: Sendable {
    private let pending = OSAllocatedUnfairLock(initialState: Counts())

    public init() {}

    public func record(_ press: Press, at time: LocalHour, app: AppIdentity) {
        pending.withLock { $0.add(press, at: time, app: app) }
    }

    public func clear() {
        pending.withLock { $0 = Counts() }
    }

    public var snapshot: Counts { pending.withLock { $0 } }

    // Never hold the event thread's lock during disk I/O.
    public func flush(to store: StatsStore) throws {
        let batch = pending.withLock { counts in
            let batch = counts
            counts = Counts()
            return batch
        }
        guard !batch.isEmpty else { return }
        do {
            try store.write(batch)
        } catch {
            pending.withLock {
                $0.rows.merge(batch.rows, uniquingKeysWith: +)
                $0.apps.merge(batch.apps) { newer, _ in newer }
            }
            throw error
        }
    }
}
