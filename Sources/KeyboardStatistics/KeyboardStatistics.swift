import AppKit
import StatsCore
import SwiftUI

@main
struct KeyboardStatistics: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var model

    var body: some Scene {
        MenuBarExtra {
            Text("今日按键 \(model.today.formatted()) 次")
            if model.saveFailed { Text("保存失败") }
            if !model.hasPermission {
                Button("允许输入监控…") { model.requestPermission() }
            }
            Divider()
            Button(model.paused ? "继续统计" : "暂停统计") { model.togglePause() }
            Button("退出") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            HStack {
                if model.paused { Image(systemName: "pause.fill") }
                Text(model.today.formatted())
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published private(set) var today = 0
    @Published private(set) var saveFailed = false
    @Published private(set) var hasPermission = false
    @Published private(set) var paused = UserDefaults.standard.bool(forKey: "paused")

    private let counter = Counter()
    private var store: StatsStore?
    private var tap: KeyboardTap?
    private var day = ""
    private var savedToday = 0
    private var ticks = 0

    private let directory: URL = {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--data-dir") {
            return URL(fileURLWithPath: args[index + 1], isDirectory: true)
        }
        return URL.applicationSupportDirectory.appending(path: "io.github.toenola.keyboard-statistics")
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(activated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(flush), name: NSWorkspace.willSleepNotification, object: nil)
        do {
            store = try StatsStore(directory: directory)
        } catch {
            saveFailed = true
        }
        updateTap()
        updateTotal()
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
    }

    func applicationWillTerminate(_ notification: Notification) {
        tap?.stop()
        flush()
    }

    private func identity(_ app: NSRunningApplication?) -> AppIdentity {
        let id = app?.bundleIdentifier ?? ""
        return AppIdentity(id: id, name: app?.localizedName ?? (id.isEmpty ? "未知应用" : id))
    }

    @objc private func activated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        tap?.activate(identity(app))
    }

    func requestPermission() {
        CGRequestListenEventAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    func togglePause() {
        paused.toggle()
        UserDefaults.standard.set(paused, forKey: "paused")
        updateTap()
        if paused { flush() }
    }

    private func updateTap() {
        hasPermission = CGPreflightListenEventAccess()
        if hasPermission && !paused {
            tap = KeyboardTap(counter: counter, frontmost: identity(NSWorkspace.shared.frontmostApplication))
        } else {
            tap?.stop()
            tap = nil
        }
    }

    @objc private func tick() {
        if CGPreflightListenEventAccess() != hasPermission { updateTap() }
        ticks += 1
        if ticks == 5 {
            ticks = 0
            flush()
        }
        updateTotal()
    }

    @objc private func flush() {
        guard !counter.snapshot.isEmpty else { return }
        do {
            if store == nil { store = try StatsStore(directory: directory) }
            try counter.flush(to: store!)
            day = "" // Reload the persisted baseline on the next menu update.
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    private func updateTotal() {
        let current = LocalHour(Date()).day
        if current != day {
            do {
                savedToday = try store?.total(on: current) ?? 0
                day = current
            } catch {
                saveFailed = true
                return
            }
        }
        let value = savedToday + counter.snapshot.total(on: current)
        if today != value { today = value }
    }
}
