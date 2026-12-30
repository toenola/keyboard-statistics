import AppKit
import Combine
import StatsCore
import SwiftUI

@main
struct KeyboardStatistics {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor @Observable
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private(set) var hasPermission = false
    private(set) var report: Report?
    private(set) var apps: [AppIdentity] = []
    private(set) var filter: AppIdentity?
    private(set) var range: StatsRange = .day
    private(set) var offset = 0
    var selection: String?
    private(set) var showsKeyboardFocus = false
    let flashes = PassthroughSubject<Int, Never>()

    private let keyboards = KeyboardMonitor()
    let layouts: [KeyboardLayout]
    let catalog: KeyboardCatalog
    private(set) var layout: KeyboardLayout
    var manualLayoutID: String? {
        didSet {
            preferences.set(manualLayoutID, forKey: "keyboardLayout")
            updateLayout(connected: keyboards.identifiers)
        }
    }

    private let directory: URL
    private let preferences: UserDefaults

    override init() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--data-dir") {
            directory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
            let suffix = directory.standardizedFileURL.path.replacingOccurrences(of: "/", with: ".")
            preferences = UserDefaults(suiteName: "io.github.toenola.keyboard-statistics.test" + suffix)!
        } else {
            directory = URL.applicationSupportDirectory.appending(path: "io.github.toenola.keyboard-statistics")
            preferences = .standard
        }
        iconOnly = preferences.bool(forKey: "iconOnly")
        paused = preferences.bool(forKey: "paused")
        layouts = try! KeyboardLayout.load(from: Bundle.main.resourceURL!.appendingPathComponent("Layouts"))
        catalog = try! KeyboardCatalog(url: Bundle.main.url(forResource: "keyboards", withExtension: "sqlite")!)
        let saved = preferences.string(forKey: "keyboardLayout")
        let initial = KeyboardLayout.select(from: layouts, connected: keyboards.identifiers,
                                            manualID: saved, catalog: catalog)
        layout = initial
        manualLayoutID = saved == initial.id ? saved : nil
        super.init()
        keyboards.onChange = { [weak self] identifiers in
            guard let self, self.manualLayoutID == nil else { return }
            self.updateLayout(connected: identifiers)
        }
    }

    private func updateLayout(connected: [String]) {
        let next = KeyboardLayout.select(from: layouts, connected: connected, manualID: manualLayoutID, catalog: catalog)
        guard next.id != layout.id else { return }
        if let selection, next.codes[selection] == nil { self.selection = nil }
        showsKeyboardFocus = false
        layout = next
    }

    private var today = 0
    private var saveFailed = false
    var iconOnly: Bool {
        didSet {
            preferences.set(iconOnly, forKey: "iconOnly")
            updateStatus()
        }
    }
    private var paused: Bool
    private var status: NSStatusItem!
    private var mainWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var visible = false
    private var store: StatsStore?
    private let counter = Counter()
    private var tap: KeyboardTap?
    private var day = ""
    private var savedToday = 0
    private var lastHour: LocalHour?
    private var ticks = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftUI also focuses the first key automatically when the window appears.
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            guard let self, let window = self.mainWindow, event.window === window else { return event }
            if event.type == .leftMouseDown {
                self.showsKeyboardFocus = false
            } else if event.keyCode == 48 {
                self.showsKeyboardFocus = true
            }
            return event
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(activated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(flush), name: NSWorkspace.willSleepNotification, object: nil)
        store = try? StatsStore(directory: directory)
        configureMenus()
        updateTap()
        updateTotal()
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)

        if CommandLine.arguments.contains("--data-dir") {
            openMain()
        } else if !preferences.bool(forKey: "launched") {
            openMain()
            preferences.set(true, forKey: "launched")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        tap?.stop()
        flush()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMain()
        return true
    }

    private func configureMenus() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let statusMenu = NSMenu()
        statusMenu.delegate = self
        menuNeedsUpdate(statusMenu)
        status.menu = statusMenu
        updateStatus()

        let bar = NSMenu()
        let menu = NSMenu()
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = menu
        menu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出键盘统计", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = bar
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "今日按键 \(today.formatted()) 次", action: nil, keyEquivalent: "")
        if saveFailed { menu.addItem(withTitle: "保存失败", action: nil, keyEquivalent: "") }
        if !hasPermission {
            menu.addItem(withTitle: "未在统计，检查输入监控…", action: #selector(requestPermission), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "打开主窗口", action: #selector(openMain), keyEquivalent: "").target = self
        menu.addItem(withTitle: paused ? "继续统计" : "暂停统计", action: #selector(togglePause), keyEquivalent: "").target = self
        menu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    func setIcon(_ palette: Palette) {
        let url = Bundle.main.url(forResource: "C-\(palette.rawValue)", withExtension: "icns")!
        NSApp.applicationIconImage = NSImage(contentsOf: url)
    }

    private static let grid: NSImage = {
        let image = NSImage(size: NSSize(width: 15, height: 15), flipped: false) { _ in
            for (column, height) in [1, 3, 2, 4].enumerated() {
                for row in 0..<4 {
                    NSColor.black.withAlphaComponent(row < height ? 1 : 0.3).setFill()
                    NSRect(x: column * 4, y: row * 4, width: 3, height: 3).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }()

    private func updateStatus() {
        status.button?.imagePosition = iconOnly ? .imageOnly : .imageLeading
        status.button?.title = iconOnly ? "" : today.formatted()
        let state = paused ? "已暂停，" : hasPermission ? "" : "未在统计，"
        status.button?.setAccessibilityLabel("\(state)今日按键 \(today.formatted()) 次")
        if paused {
            status.button?.image = NSImage(systemSymbolName: "pause.fill", accessibilityDescription: "已暂停")
        } else if !hasPermission {
            status.button?.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "未在统计")
        } else {
            status.button?.image = Self.grid
        }
    }

    @objc private func openMain() {
        NSApp.setActivationPolicy(.regular)
        setIcon(Palette(rawValue: preferences.integer(forKey: "palette")) ?? .berry)
        if mainWindow == nil {
            let available = NSScreen.main!.visibleFrame
            let aspect = layout.bounds.width / layout.bounds.height
            // Reserve the fixed header, summary, off-layout line and rankings.
            let width = min(1120, max(940, (available.height - 456) * aspect + 64))
            let height = min(available.height, 456 + (width - 64) / aspect)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "键盘统计"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.delegate = self
            mainWindow = window
            refresh()
            let view = NSHostingView(rootView: DashboardView(model: self, keyboardAspect: aspect)
                .defaultAppStorage(preferences))
            view.sizingOptions = []
            window.contentView = view
            NSLayoutConstraint.activate([
                view.widthAnchor.constraint(greaterThanOrEqualToConstant: 940),
                view.heightAnchor.constraint(greaterThanOrEqualToConstant: 640),
            ])
            window.center()
        }
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "设置"
            window.delegate = self
            let view = NSHostingView(rootView: SettingsView(model: self).defaultAppStorage(preferences))
            window.contentView = view
            window.setContentSize(view.fittingSize)
            window.center()
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSWindow === mainWindow { showsKeyboardFocus = false }
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === mainWindow {
            showsKeyboardFocus = false
            visible = false
            tap?.onPress(nil)
            mainWindow = nil
            NSApp.setActivationPolicy(.accessory)
        } else {
            settingsWindow = nil
        }
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === mainWindow else { return }
        visible = window.occlusionState.contains(.visible)
        if visible { refresh() }
        connectFlashes()
    }

    private func connectFlashes() {
        guard visible else {
            tap?.onPress(nil)
            return
        }
        tap?.onPress { [weak self] code in
            guard let self, self.visible else { return }
            self.flashes.send(code)
        }
    }

    func show(_ range: StatsRange, offset: Int = 0) {
        self.range = range
        self.offset = offset
        refresh()
    }

    func filterBy(_ app: AppIdentity?) {
        filter = app
        refresh()
    }

    func select(_ label: String) {
        selection = selection == label ? nil : label
    }

    private func refresh() {
        guard let store else { return }
        let pending = counter.snapshot
        let now = Date()
        do {
            let result = try store.report(range, offset: offset, now: now, appID: filter?.id, pending: pending)
            if let result {
                if filter == nil {
                    apps = result.apps.map(\.app)
                } else {
                    apps = try store.appList(in: result.period, pending: pending)
                }
            }
            report = result
            lastHour = LocalHour(now)
        } catch {
            report = nil
        }
    }

    func clearData() throws {
        guard let store else { throw CocoaError(.fileWriteUnknown) }
        try store.clear()
        counter.clear()
        savedToday = 0
        today = 0
        day = ""
        saveFailed = false
        filter = nil
        selection = nil
        offset = 0
        updateStatus()
        if visible { refresh() }
    }

    private func identity(_ app: NSRunningApplication?) -> AppIdentity {
        let id = app?.bundleIdentifier ?? ""
        return AppIdentity(id: id, name: app?.localizedName ?? id)
    }

    @objc private func activated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        tap?.activate(identity(app))
    }

    @objc func requestPermission() {
        CGRequestListenEventAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc private func togglePause() {
        paused.toggle()
        preferences.set(paused, forKey: "paused")
        updateTap()
        if paused { flush() }
        updateStatus()
    }

    private func updateTap() {
        if paused || tap?.isValid == false {
            tap?.stop()
            tap = nil
        }
        if !paused && tap == nil && KeyboardTap.accessGranted {
            tap = KeyboardTap(counter: counter, frontmost: identity(NSWorkspace.shared.frontmostApplication))
            connectFlashes()
        }
        let available = paused ? KeyboardTap.accessGranted : tap != nil
        if hasPermission != available {
            hasPermission = available
            updateStatus()
        }
    }

    @objc private func tick() {
        ticks += 1
        if ticks == 5 {
            ticks = 0
            flush()
        }
        if !paused && (tap == nil || ticks == 0) { updateTap() }
        let previous = today
        updateTotal()
        guard visible else { return }
        if previous != today || lastHour != LocalHour(Date()) { refresh() }
    }

    @objc private func flush() {
        guard !counter.snapshot.isEmpty else { return }
        do {
            if store == nil { store = try StatsStore(directory: directory) }
            try counter.flush(to: store!)
            day = ""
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
                return
            }
        }
        let value = savedToday + counter.snapshot.total(on: current)
        if today != value {
            today = value
            updateStatus()
        }
    }
}
