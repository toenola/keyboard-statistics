import CoreGraphics
import Foundation
import IOKit.hidsystem
import os
import StatsCore

// The port is assigned once before starting the thread. Access to the active app
// is serialized with stop(), so no event can enter the counter after the final flush.
final class KeyboardTap: @unchecked Sendable {
    private let app: OSAllocatedUnfairLock<AppIdentity?>
    typealias Flash = @MainActor @Sendable (Int) -> Void
    private let flash = OSAllocatedUnfairLock<Flash?>(initialState: nil)
    private let counter: Counter
    private var port: CFMachPort!

    static var accessGranted: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    var isValid: Bool {
        CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port)
    }

    init?(counter: Counter, frontmost: AppIdentity) {
        self.counter = counter
        app = OSAllocatedUnfairLock(initialState: frontmost)
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, context in
                let tap = Unmanaged<KeyboardTap>.fromOpaque(context!).takeUnretainedValue()
                tap.handle(type, event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )
        guard port != nil else { return nil }
        // A denied listen-only tap can still have a valid Mach port but be disabled.
        guard isValid else {
            CFMachPortInvalidate(port)
            return nil
        }
        Thread.detachNewThread { [self] in
            let source = CFMachPortCreateRunLoopSource(nil, port, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
            // The tap callback holds an unretained pointer to this instance.
            withExtendedLifetime(self) { CFRunLoopRun() }
        }
    }

    func onPress(_ notify: Flash?) {
        flash.withLock { $0 = notify }
    }

    func activate(_ frontmost: AppIdentity) {
        app.withLock { $0 = frontmost }
    }

    func stop() {
        app.withLock { $0 = nil }
        CFMachPortInvalidate(port)
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        let input: Keys.Event
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            CGEvent.tapEnable(tap: port, enable: true)
            return
        case .keyDown:
            input = .keyDown(isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        case .flagsChanged:
            input = .flagsChanged
        default:
            return
        }
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        guard let press = Keys.press(input, code: code, flags: event.flags) else { return }
        let time = LocalHour(Date())
        app.withLock { current in
            if let current {
                counter.record(press, at: time, app: current)
                if let notify = flash.withLock({ $0 }) {
                    DispatchQueue.main.async { notify(code) }
                }
            }
        }
    }
}
