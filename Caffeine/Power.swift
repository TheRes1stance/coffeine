import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import CoreGraphics
import Foundation

// Thin wrappers around the system's power, lid and lock functions.

let lowBatteryPercent = 20   // on battery at this level or below the lid mode is paused

// A power assertion that is either held or not. The system drops it by itself if the app dies.
@MainActor
final class Assertion {
    private let type: String
    private var id: IOPMAssertionID?

    init(_ type: String) { self.type = type }

    var held: Bool {
        get { id != nil }
        set {
            if newValue, id == nil {
                var new = IOPMAssertionID(0)
                let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                         "Caffeine" as CFString, &new)
                if result == kIOReturnSuccess { id = new }
                else { NSLog("Caffeine: assertion \(type) failed: \(result)") }
            } else if !newValue, let old = id {
                IOPMAssertionRelease(old)
                id = nil
            }
        }
    }
}

// If the app crashes or is killed while the lid is disabled, the Mac keeps ignoring the lid. So a second copy
// of the app waits on a pipe from the first one, which closes however that process ends, and gives the lid back.
@MainActor
enum LidGuard {
    static let argument = "--lid-guard"
    private static var process: Process?
    private static var pipe: Pipe?

    // in the app: starts the guard unless it is already running
    static func start() {
        guard process?.isRunning != true, let executable = Bundle.main.executableURL else { return }
        let new = Process()
        let link = Pipe()
        new.executableURL = executable
        new.arguments = [argument]
        new.standardInput = link
        do { try new.run() }
        catch { return NSLog("Caffeine: can't start the lid guard: \(error.localizedDescription)") }
        process = new
        pipe = link
    }

    // in the guard: returns only when the app is gone
    static func run() -> Never {
        _ = try? FileHandle.standardInput.readToEnd()
        Power.setClamshellSleep(disabled: false)
        exit(0)
    }
}

enum Power {
    private static func rootDomain() -> io_service_t {
        IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    }

    // Turns "closing the lid puts the Mac to sleep" off or back on. Needs no root.
    // kPMSetClamshellSleepState is declared in IOPMLibDefs.h but has no public wrapper.
    @discardableResult
    static func setClamshellSleep(disabled: Bool) -> Bool {
        let setClamshellSleepState: UInt32 = 12
        let service = rootDomain()
        defer { IOObjectRelease(service) }
        var connection = io_connect_t(0)
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return false }
        defer { IOServiceClose(connection) }
        var input: UInt64 = disabled ? 1 : 0
        let result = IOConnectCallScalarMethod(connection, setClamshellSleepState, &input, 1, nil, nil)
        if result != KERN_SUCCESS { NSLog("Caffeine: clamshell call failed: \(result)") }
        return result == KERN_SUCCESS
    }

    // false on Macs without a lid
    static var lidIsClosed: Bool {
        let service = rootDomain()
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return value?.takeRetainedValue() as? Bool ?? false
    }

    static var hasExternalDisplay: Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    static var screenIsLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    static func sleepNow() { pmset("sleepnow") }

    // needs no root
    private static func pmset(_ command: String) {
        do { _ = try Process.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: [command]) }
        catch { NSLog("Caffeine: pmset \(command) failed: \(error.localizedDescription)") }
    }

    // The same as Lock Screen in the Apple menu. There is no public function for it.
    static func lockScreen() {
        typealias LockFunction = @convention(c) () -> Int32
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        guard let handle = dlopen(path, RTLD_NOW), let symbol = dlsym(handle, "SACLockScreenImmediate") else {
            NSLog("Caffeine: can't lock the screen")
            return
        }
        _ = unsafeBitCast(symbol, to: LockFunction.self)()
    }

    static var batteryIsLow: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return sources.contains { source in
            guard let battery = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  battery[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue,
                  let current = battery[kIOPSCurrentCapacityKey] as? Int,
                  let full = battery[kIOPSMaxCapacityKey] as? Int, full > 0 else { return false }
            return current * 100 <= full * lowBatteryPercent
        }
    }
}
