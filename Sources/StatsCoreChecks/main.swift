import CoreGraphics
import Foundation
import SQLite3
import StatsCore

private let editor = AppIdentity(id: "com.example.editor", name: "编辑器")
private let browser = AppIdentity(id: "com.example.browser", name: "浏览器")

private func check(_ condition: Bool, line: Int = #line) {
    if !condition {
        print("检查失败，第 \(line) 行")
        exit(1)
    }
}

private func date(_ month: Int, _ day: Int, _ hour: Int) -> Date {
    let parts = DateComponents(year: 2026, month: month, day: day, hour: hour, minute: 30)
    return Calendar(identifier: .gregorian).date(from: parts)!
}

private func rules() {
    check(AppIdentity(id: "", name: "无标识的程序").name == "未知应用")
    let down = Keys.Event.keyDown(isRepeat: false)
    check(Keys.press(.keyDown(isRepeat: true), code: 8, flags: .maskCommand) == nil)
    check(Keys.press(down, code: 63, flags: []) == nil)
    check(Keys.press(down, code: 179, flags: .maskSecondaryFn) == nil)
    check(Keys.press(.flagsChanged, code: 63, flags: .maskSecondaryFn) == nil)
    check(Keys.press(.flagsChanged, code: 57, flags: .maskAlphaShift)?.code == 57)
    check(Keys.press(.flagsChanged, code: 57, flags: [])?.code == 57)
    let sides: [(Int, Int, UInt64, UInt64, CGEventFlags)] = [
        (55, 54, 8, 16, .maskCommand), (56, 60, 2, 4, .maskShift),
        (58, 61, 32, 64, .maskAlternate), (59, 62, 1, 8192, .maskControl),
    ]
    for (left, right, l, r, shared) in sides {
        let leftOnly = CGEventFlags(rawValue: shared.rawValue | l)
        let both = CGEventFlags(rawValue: shared.rawValue | l | r)
        let rightOnly = CGEventFlags(rawValue: shared.rawValue | r)
        check(Keys.press(.flagsChanged, code: left, flags: leftOnly) == Press(code: left))
        check(Keys.press(.flagsChanged, code: right, flags: both) == Press(code: right))
        check(Keys.press(.flagsChanged, code: left, flags: rightOnly) == nil)
        check(Keys.press(.flagsChanged, code: right, flags: leftOnly) == nil)
        check(Keys.press(.flagsChanged, code: right, flags: []) == nil)
    }
    check(Keys.press(down, code: 8, flags: [.maskAlphaShift, .maskSecondaryFn]) == Press(code: 8))
    for trigger: CGEventFlags in [.maskCommand, .maskAlternate, .maskControl] {
        let flags = trigger.union([.maskShift, .maskAlphaShift, .maskSecondaryFn])
        check(Keys.press(down, code: 8, flags: flags)?.modifiers == trigger.union(.maskShift))
    }
    let left = Keys.press(down, code: 8, flags: CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 8))
    let right = Keys.press(down, code: 8, flags: CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 16))
    check(left == right && right?.modifiers == .maskCommand)
    check(Keys.labels[123] == "←" && Keys.labels[96] == "F5")
}

private func shiftShortcuts(_ directory: URL) throws {
    let store = try StatsStore(directory: directory)
    let now = date(3, 1, 10)
    let time = LocalHour(now)
    let shift = CGEventFlags(rawValue: CGEventFlags.maskShift.rawValue | 2)
    let down = Keys.Event.keyDown(isRepeat: false)
    var held = Counts()
    held.add(Keys.press(.flagsChanged, code: 56, flags: shift)!, at: time, app: editor)
    let alone = try store.report(.day, now: now, pending: held)!
    check(alone.total == 1 && alone.shortcuts.isEmpty)

    var letter = held
    letter.add(Keys.press(down, code: 0, flags: shift)!, at: time, app: editor)
    let upper = try store.report(.day, now: now, pending: letter)!
    check(upper.total == 2 && upper.keyCounts == [56: 1, 0: 1] && upper.shortcuts.isEmpty)

    for code in [18, 48, 123] {
        var batch = held
        batch.add(Keys.press(down, code: code, flags: shift)!, at: time, app: editor)
        check(Keys.press(.keyDown(isRepeat: true), code: code, flags: shift) == nil)
        let report = try store.report(.day, now: now, pending: batch)!
        check(report.total == 2 && report.keyCounts == [56: 1, code: 1])
        check(report.shortcuts.count == 1 && report.shortcuts[0].count == 1)
        check(report.shortcuts[0].press == Press(code: code, modifiers: .maskShift))
    }

    let flags = shift.union(CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 8))
    var redo = held
    redo.add(Keys.press(.flagsChanged, code: 55, flags: flags)!, at: time, app: editor)
    redo.add(Keys.press(down, code: 6, flags: flags)!, at: time, app: editor)
    let combined = try store.report(.day, now: now, pending: redo)!
    check(combined.total == 3)
    check(combined.shortcuts.count == 1 && combined.shortcuts[0].count == 1)
    check(combined.shortcuts[0].press == Press(code: 6, modifiers: [.maskCommand, .maskShift]))
}

private func persistence(_ directory: URL) throws {
    let counter = Counter()
    let first = LocalHour(date(2, 28, 22))
    let next = LocalHour(date(2, 28, 23))
    let midnight = LocalHour(date(3, 1, 0))
    let press = Press(code: 8, modifiers: [.maskCommand, .maskShift])
    let path = directory.appendingPathComponent("stats.sqlite").path
    do {
        let store = try StatsStore(directory: directory)
        let files = FileManager.default
        check(try files.attributesOfItem(atPath: directory.path)[.posixPermissions] as? Int == 0o700)
        check(try files.attributesOfItem(atPath: path)[.posixPermissions] as? Int == 0o600)
        let empty = try store.report(.day, now: date(3, 1, 0))!
        check(empty.total == 0 && empty.comparison == nil && !empty.period.canGoBack)
        counter.record(press, at: first, app: editor)
        counter.record(press, at: next, app: editor)
        counter.record(press, at: midnight, app: browser)
        try counter.flush(to: store)
        check(counter.snapshot.isEmpty)
        counter.record(press, at: next, app: editor)

        var connection: OpaquePointer?
        check(sqlite3_open(path, &connection) == SQLITE_OK)
        defer { sqlite3_close(connection) }
        let trigger = """
            CREATE TRIGGER fail_write BEFORE INSERT ON shortcuts
            BEGIN SELECT RAISE(ABORT, 'test'); END
            """
        check(sqlite3_exec(connection, trigger, nil, nil, nil) == SQLITE_OK)
        do {
            try counter.flush(to: store)
            check(false)
        } catch {
            check(counter.snapshot.total(on: next.day) == 1)
        }
        check(try store.total(on: next.day) == 2)
        counter.record(press, at: next, app: editor)
        let combined = try store.report(.all, now: date(3, 1, 1), pending: counter.snapshot)!
        check(combined.total == 5 && combined.shortcuts.first?.count == 5)
        check(sqlite3_exec(connection, "DROP TRIGGER fail_write", nil, nil, nil) == SQLITE_OK)
        try counter.flush(to: store)
        try counter.flush(to: store)
        check(counter.snapshot.isEmpty)
    }
    let reopened = try StatsStore(directory: directory)
    let yesterday = try reopened.report(.day, offset: -1, now: date(3, 1, 1))!
    check(yesterday.total == 4 && yesterday.distribution[22] == 1 && yesterday.distribution[23] == 3)
    check(yesterday.shortcuts.count == 1 && yesterday.shortcuts[0].count == 4)
    check(yesterday.shortcuts[0].press == press && yesterday.apps[0].app.name == editor.name)
    let today = try reopened.report(.day, now: date(3, 1, 1))!
    check(today.total == 1 && today.distribution[0] == 1 && today.apps[0].app.id == browser.id)
}

private func queries(_ directory: URL) throws {
    let store = try StatsStore(directory: directory)
    var batch = Counts()
    func add(_ month: Int, _ day: Int, _ hour: Int, _ app: AppIdentity, _ count: Int, _ press: Press? = nil) {
        let key = press ?? Press(code: app.id == editor.id ? 8 : 123)
        batch.add(key, at: LocalHour(date(month, day, hour)), app: app, count: count)
    }
    add(1, 30, 22, browser, 1)
    add(2, 1, 0, editor, 11)
    add(2, 28, 23, browser, 22)
    add(3, 1, 0, editor, 7)
    add(3, 18, 9, editor, 13)
    add(3, 24, 9, browser, 14)
    add(3, 24, 10, editor, 15)
    add(3, 25, 0, editor, 2)
    add(3, 30, 9, editor, 5)
    add(3, 30, 10, browser, 6)
    let copy = Press(code: 8, modifiers: .maskCommand)
    add(3, 31, 9, editor, 3, copy)
    add(3, 31, 9, browser, 2, copy)
    add(3, 31, 10, browser, 4)
    add(3, 31, 10, editor, 1, Press(code: 6, modifiers: [.maskCommand, .maskShift]))
    try store.write(batch)

    let now = date(3, 31, 10)
    func report(_ range: StatsRange, _ offset: Int = 0) throws -> Report {
        try store.report(range, offset: offset, now: now)!
    }
    let cases: [(StatsRange, Int, Int, Int, Int)] = [
        (.day, 10, 24, 4, 3), (.week, 23, 7, 11, 10),
        (.month, 72, 31, 46, 45), (.all, 106, 3, 57, 56),
    ]
    for (range, total, length, appTotal, selected) in cases {
        let full = try report(range)
        check(full.total == total && full.distribution.count == length)
        check(full.distribution.reduce(0, +) == total && full.keyCounts.values.reduce(0, +) == total)
        check(full.apps.count == 2 && full.apps.first { $0.app.id == editor.id }?.count == appTotal)
        check(full.shortcuts.count == 2 && full.shortcuts[0].press == copy && full.shortcuts[0].count == 5)
        let app = try store.report(range, now: now, appID: editor.id)!
        check(app.total == appTotal && app.apps.count == 1 && app.shortcuts[0].count == 3)
        check(app.distribution.reduce(0, +) == appTotal)
        let key = try store.report(range, now: now, appID: editor.id, keyCodes: [8])!
        check(key.total == appTotal && key.keyCounts == [8: selected])
        check(key.distribution.reduce(0, +) == selected)
        let arrow = try store.report(range, now: now, keyCodes: [123])!
        check(arrow.keyCounts == [123: total - appTotal - 2])
        check(arrow.distribution.reduce(0, +) == total - appTotal - 2)
    }
    let today = try report(.day)
    check(today.distribution[9] == 5 && today.distribution[10] == 5)
    check(today.comparison?.current == 5 && today.comparison?.previous == 5)
    check(try store.report(.day, now: now, appID: editor.id)?.comparison?.current == 3)
    check(try store.report(.day, now: now, appID: browser.id)?.comparison == nil)
    check(try report(.day, -1).comparison == nil)
    let week = try report(.week)
    check(week.distribution == [2, 0, 0, 0, 0, 11, 10])
    check(week.comparison?.current == 18 && week.comparison?.previous == 27)
    check(try report(.week, -1).total == 42)
    let month = try report(.month)
    check(month.distribution[0] == 7 && month.distribution[30] == 10)
    check(month.comparison?.current == 67 && month.comparison?.previous == 33)
    check(try store.report(.month, now: date(3, 18, 9))?.comparison?.previous == 11)
    let february = try report(.month, -1)
    check(february.total == 33 && february.distribution.count == 28 && february.comparison == nil)
    let january = try report(.month, -2)
    check(!january.period.canGoBack && january.period.canGoForward && !month.period.canGoForward)
    check(try store.report(.month, offset: -3, now: now) == nil)
    check(try store.report(.day, offset: 1, now: now) == nil)
    let all = try report(.all)
    check(all.period.buckets == ["2026-01", "2026-02", "2026-03"])
    check(all.distribution == [1, 33, 72] && all.comparison == nil)
    check(try store.report(.all, offset: -1, now: now) == nil)
    let late = try store.report(.day, now: date(1, 31, 23))!
    check(late.comparison == nil)
    let past = try store.report(.month, offset: -1, now: date(4, 4, 2))!
    check(past.comparison?.previous == 33 && past.comparison?.current == 72)
    check(week.distribution(for: [8, 6]) == [2, 0, 0, 0, 0, 5, 6])
    check(all.hasData)
    check(try store.appList(in: all.period, pending: Counts()).count == 2)
    let counter = Counter()
    counter.record(copy, at: LocalHour(now), app: browser)
    try store.clear()
    counter.clear()
    try counter.flush(to: store)
    let cleared = try store.report(.all, now: now, pending: counter.snapshot)!
    check(!cleared.hasData && cleared.total == 0 && cleared.shortcuts.isEmpty && cleared.apps.isEmpty)
}

private func futureAndDeletion(_ directory: URL) throws {
    let store = try StatsStore(directory: directory)
    let marker = AppIdentity(id: "com.example.erase-marker-id", name: "erase-marker-name")
    let file = directory.appendingPathComponent("stats.sqlite")
    var batch = Counts()
    batch.add(Press(code: 8, modifiers: .maskCommand), at: LocalHour(date(3, 1, 1)), app: marker)
    try store.write(batch)
    let now = date(2, 28, 20)
    for range: StatsRange in [.day, .week, .month, .all] {
        let report = try store.report(range, now: now)
        check(report?.period.endDay == "2026-02-28" && report?.total == 0)
        check(report?.period.canGoBack == false)
        if range == .all { check(report?.period.startDay == "2026-02-28") }
    }
    let before = try Data(contentsOf: file)
    try store.clear()
    let after = try Data(contentsOf: file)
    for token in [marker.id, marker.name] {
        let bytes = Data(token.utf8)
        check(before.range(of: bytes) != nil)
        check(after.range(of: bytes) == nil)
    }
}

private func layoutChecks() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let layouts = try KeyboardLayout.load(from: root.appendingPathComponent("Resources/Layouts"))
    let catalog = try KeyboardCatalog(url: root.appendingPathComponent("Resources/keyboards.sqlite"))
    let entries = try catalog.entries()
    check(!entries.isEmpty)
    for entry in entries {
        let layout = try catalog.layout(id: entry.id)!
        check(!layout.keys.isEmpty && layout.keys.allSatisfy { Keys.labels[$0.code] != nil })
    }
    check(try catalog.match("FEED:0000") == nil)
    check(KeyboardLayout.select(from: layouts, connected: ["FEED:0000"], catalog: catalog).id == "tkl-87")
    check(KeyboardLayout.select(from: layouts, connected: ["4F53:5350", "4B42:6071"],
                                catalog: catalog).id == "qmk/dztech/tofu60")
    check(KeyboardLayout.select(from: layouts, connected: ["4F53:5350"], catalog: catalog).id == "owlab-spring")
    check(KeyboardLayout.select(from: layouts, connected: ["4F53:5350"],
                                manualID: entries[0].id, catalog: catalog).id == entries[0].id)
    check(layouts.count == 23 && Set(layouts.map(\.id)).count == 23)
    check(layouts.prefix(2).map(\.id) == ["owlab-spring", "tkl-87"])
    let names = layouts.dropFirst(2).map(\.name)
    check(names == names.sorted())
    let spring = KeyboardLayout.select(from: layouts, connected: ["4F53:5350", "FFFF:FFFF"])
    let standard = KeyboardLayout.select(from: layouts, connected: ["FFFF:FFFF"])
    check(spring.name == "OwLab Spring" && spring.keys.count == 67)
    check(standard.name == "标准 87 键" && standard.keys.count == 87)
    check(standard.id == "tkl-87" && spring.id == "owlab-spring")
    check(KeyboardLayout.select(from: layouts.reversed(), connected: []).id == "tkl-87")
    check(KeyboardLayout.select(from: layouts, connected: spring.devices, manualID: "planck").id == "planck")
    check(KeyboardLayout.select(from: layouts, connected: spring.devices, manualID: "missing").id == spring.id)
    check(layouts.first { $0.id == "kyria" }?.copies["⇧"] == 4)
    check(spring.keys.allSatisfy { $0.height == 1 })
    check(layouts.first { $0.id == "corne-6" }!.keys.contains { $0.height == 1.5 })
    check(layouts.flatMap(\.keys).allSatisfy { Keys.labels[$0.code] != nil })
    check(spring.codes["⌘"] == [55, 54] && standard.codes["⌥"] == [58, 61])
    check(standard.codes["Ins"] == [114] && spring.codes["Ins"] == nil)
    let fixture = Data(#"{"name":"Second","devices":["1234:5678"],"keys":[]}"#.utf8)
    let second = try KeyboardLayout(id: "second", data: fixture)
    let both = layouts + [second]
    check(KeyboardLayout.select(from: both, connected: ["4F53:5350", "1234:5678"]).id == second.id)
    check(KeyboardLayout.select(from: both, connected: ["1234:5678", "4F53:5350"]).id == spring.id)
}

private func run() throws {
    let args = CommandLine.arguments
    if args.count == 3 && args[1] == "--seed-demo" {
        try seedDemo(in: URL(fileURLWithPath: args[2], isDirectory: true))
        print("示例数据已生成")
        return
    }
    let files = FileManager.default
    let base = args.count == 3 && args[1] == "--data-dir"
        ? URL(fileURLWithPath: args[2], isDirectory: true) : files.temporaryDirectory
    let root = base.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    rules()
    var counts = Keys.labels.mapValues { _ in 1 }
    counts[63] = 0
    counts[999] = 7
    let groups = KeyGroup.grouped(counts)
    let labels = groups.values.flatMap { $0.keys }
    check(Set(labels).count == labels.count)
    check(groups.values.flatMap { $0.values }.reduce(0, +) == counts.values.reduce(0, +))
    check(groups[.letters]?.count == 26 && groups[.functions]?["⌘"] == 2)
    check(["§", "¥", "_", "1", "."].allSatisfy { groups[.symbols]?[$0] == 1 })
    check(["Num *", "←", "F1", "Space"].allSatisfy { groups[.functions]?[$0] == 1 })
    check(groups[.functions]?["#999"] == 7 && !labels.contains("Fn"))
    try shiftShortcuts(root.appendingPathComponent("shift"))
    try layoutChecks()
    try persistence(root.appendingPathComponent("persistence"))
    try queries(root.appendingPathComponent("queries"))
    try futureAndDeletion(root.appendingPathComponent("deletion"))
    print("StatsCoreChecks 全部通过")
}

do {
    try run()
} catch {
    print("数据库或文件操作失败")
    exit(1)
}
