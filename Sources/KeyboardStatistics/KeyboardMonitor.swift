import Foundation
import IOKit.hid

@MainActor
final class KeyboardMonitor {
    // Observe device membership only. The manager never schedules or opens the devices.
    private let manager = IOHIDManagerCreate(nil, IOHIDManagerOptions.independentDevices.rawValue)
    private var devices: [IOHIDDevice] = []
    var onChange: (([String]) -> Void)?

    var identifiers: [String] {
        devices.compactMap { device in
            guard let vendor = IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? NSNumber,
                  let product = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? NSNumber else {
                return nil
            }
            return String(format: "%04X:%04X", vendor.uint32Value, product.uint32Value)
        }
    }

    init() {
        let matching = [kIOHIDDeviceUsagePageKey: 1, kIOHIDDeviceUsageKey: 6]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        if let current = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> {
            devices = Array(current)
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated {
                guard !monitor.devices.contains(device) else { return }
                monitor.devices.append(device)
                monitor.onChange?(monitor.identifiers)
            }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated {
                monitor.devices.removeAll { $0 == device }
                monitor.onChange?(monitor.identifiers)
            }
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }
}
