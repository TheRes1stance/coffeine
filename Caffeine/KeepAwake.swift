import Cocoa
import IOKit.pwr_mgt

// The state of the cup and what it means for the system:
//   cup full            the Mac doesn't idle-sleep
//   … and unlocked      the display may turn off and the Mac lock as usual, or stays on if that is not allowed
//   … and locked        macOS turns the display off as usual
//   … and lid setting   closing the lid doesn't put the Mac to sleep
// Any system sleep (Apple menu → Sleep, or closing the lid without the lid setting) empties the cup.

// Settings kept in UserDefaults
enum Settings {
    static var allowDisplaySleep: Bool {   // on unless the user has turned it off
        get {
            let defaults = UserDefaults.standard
            if let allow = defaults.object(forKey: "allowDisplaySleep") as? Bool { return allow }
            // earlier versions kept the opposite setting under another name
            if let keep = defaults.object(forKey: "keepDisplayOn") as? Bool { return !keep }
            return true
        }
        set { UserDefaults.standard.set(newValue, forKey: "allowDisplaySleep") }
    }
    static var lidMode: Bool {
        get { UserDefaults.standard.bool(forKey: "stayAwakeWithLidClosed") }
        set { UserDefaults.standard.set(newValue, forKey: "stayAwakeWithLidClosed") }
    }
}

@MainActor
final class KeepAwake: NSObject {
    private(set) var isActive = false
    private(set) var expiry: Date?              // nil = indefinitely
    private(set) var lidSleepDisabled = false
    var onChange: () -> Void = {}

    let system = Assertion(kIOPMAssertPreventUserIdleSystemSleep)
    let display = Assertion(kIOPMAssertPreventUserIdleDisplaySleep)
    private var locked = Power.screenIsLocked
    private var switchedOut = false             // another user's session is on screen
    private var lidWasExposed = false           // closed with no external display
    private var expiryTimer: Timer?
    private var lidTimer: Timer?

    override init() {
        super.init()
        // a copy that crashed may have left the lid disabled
        Power.setClamshellSleep(disabled: false)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sessionResigned),
                              name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sessionBecameActive),
                              name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)

        // deliverImmediately: a menu bar app is never "active", so the default would hold these back
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(screenLocked), name: Notification.Name("com.apple.screenIsLocked"),
                                object: nil, suspensionBehavior: .deliverImmediately)
        distributed.addObserver(self, selector: #selector(screenUnlocked), name: Notification.Name("com.apple.screenIsUnlocked"),
                                object: nil, suspensionBehavior: .deliverImmediately)
    }

    func start(minutes: Int) {
        start(until: minutes > 0 ? Date().addingTimeInterval(TimeInterval(minutes * 60)) : nil)
    }

    // nil = indefinitely
    func start(until date: Date?) {
        isActive = true
        locked = Power.screenIsLocked
        expiryTimer?.invalidate()
        expiryTimer = nil
        expiry = nil
        if let date {
            let timer = Timer(fireAt: date, interval: 0, target: self, selector: #selector(expired), userInfo: nil, repeats: false)
            RunLoop.main.add(timer, forMode: .common)
            expiry = date
            expiryTimer = timer
        }
        apply()
    }

    func stop() {
        isActive = false
        expiryTimer?.invalidate()
        expiryTimer = nil
        expiry = nil
        apply()
    }

    // Makes the system match the state above. Safe to call at any time.
    func apply() {
        system.held = isActive
        display.held = isActive && !Settings.allowDisplaySleep && !locked && !switchedOut

        let lidWanted = isActive && Settings.lidMode
        if lidWanted && !Power.batteryIsLow {
            LidGuard.start()
            lidSleepDisabled = Power.setClamshellSleep(disabled: true)
        } else if lidSleepDisabled {
            lidSleepDisabled = false
            Power.setClamshellSleep(disabled: false)
            if lidWanted { sleepIfLidClosed() }   // still wanted, so it's the low battery
        }

        if lidWanted, lidTimer == nil {
            let timer = Timer(timeInterval: 1, target: self, selector: #selector(watchLid), userInfo: nil, repeats: true)
            timer.tolerance = 0.3
            RunLoop.main.add(timer, forMode: .common)
            lidTimer = timer
        } else if !lidWanted {
            lidTimer?.invalidate()
            lidTimer = nil
            lidWasExposed = false
        }
        onChange()
    }

    // Giving the lid back doesn't surely put an already closed Mac to sleep, and on AC it might never idle-sleep
    private func sleepIfLidClosed() {
        if Power.lidIsClosed && !Power.hasExternalDisplay { Power.sleepNow() }
    }

    // Runs while the lid mode is wanted: locks the screen when the lid is closed, and watches the battery.
    @objc private func watchLid() {
        if lidSleepDisabled == Power.batteryIsLow {
            apply()
        } else if lidSleepDisabled {
            Power.setClamshellSleep(disabled: true)   // in case the system has reset it meanwhile
        }
        // with the lid disabled the Mac doesn't lock by itself, so anyone could open it and get in
        let exposed = lidSleepDisabled && Power.lidIsClosed && !Power.hasExternalDisplay
        if exposed && !lidWasExposed { Power.lockScreen() }
        lidWasExposed = exposed
    }

    @objc private func expired() {
        let lidWasDisabled = lidSleepDisabled
        stop()
        if lidWasDisabled { sleepIfLidClosed() }
    }
    @objc private func willSleep() { stop() }

    // timers don't run during sleep
    @objc private func didWake() {
        locked = Power.screenIsLocked
        if let expiry, expiry <= Date() { stop() } else { apply() }
    }

    @objc func screenLocked() { locked = true; apply() }
    @objc func screenUnlocked() { locked = false; apply() }
    @objc private func sessionResigned() { switchedOut = true; apply() }
    @objc private func sessionBecameActive() { switchedOut = false; apply() }
}
