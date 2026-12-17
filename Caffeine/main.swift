import Cocoa
import ServiceManagement

// Without a Dock icon the app isn't active when its menu is used, and macOS may ignore NSApp.activate()
// (even with ignoringOtherApps), so the window would open behind other apps' windows.
// orderFrontRegardless puts it on top even when activation is refused.
@MainActor
func bringToFront(_ window: NSWindow) {
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()
}

// "2 h 5 min left"
func timeLeft(until date: Date) -> String {
    let minutes = Int((date.timeIntervalSinceNow / 60).rounded(.up))
    if minutes >= 60 {
        return minutes % 60 == 0 ? "\(minutes / 60) h left" : "\(minutes / 60) h \(minutes % 60) min left"
    }
    return "\(max(minutes, 1)) min left"
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let keepAwake = KeepAwake()
    private let menu = NSMenu()
    private lazy var statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private lazy var lidItem = NSMenuItem(title: "Stay awake with the lid closed", action: #selector(toggleLid),
                                          keyEquivalent: "")
    private lazy var displayItem = NSMenuItem(title: "Allow display to sleep", action: #selector(toggleDisplay),
                                              keyEquivalent: "")
    private let statusSeparator = NSMenuItem.separator()
    private lazy var loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private var signalSources: [any DispatchSourceSignal] = []
    // A click on the cup is always indefinitely; the two sliders in the menu choose a time, and the menu item
    // above each of them, titled with the choice, starts the cup
    fileprivate lazy var forItem = NSMenuItem(title: "", action: #selector(activateFor), keyEquivalent: "")
    fileprivate lazy var untilItem = NSMenuItem(title: "", action: #selector(activateUntil), keyEquivalent: "")
    // How the cup was started, to show it in the menu: nil while the cup is empty
    fileprivate enum Started: Equatable { case forStop(Int), until }
    fileprivate var started: Started?
    private let forRow = SliderRow(title: "Activate for", steps: forStops.count, hasMarks: true)
    private let untilRow = SliderRow(title: "Activate until", steps: untilSteps, hasMarks: true)
    private var untilDates: [Date] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        lidItem.toolTip = "Works while the cup is full. Closing the lid locks the screen unless an external "
            + "display is connected. A closed Mac gets warm: don't put it in a bag."

        displayItem.toolTip = "While the cup is full, the display may turn off and the Mac lock as usual, "
            + "while the Mac keeps working."

        menu.addItem(statusLine)
        menu.addItem(statusSeparator)
        for (item, row) in [(forItem, forRow), (untilItem, untilRow)] {
            menu.addItem(item)
            let rowItem = NSMenuItem()
            rowItem.view = row
            menu.addItem(rowItem)
        }
        setUpSliders()
        menu.addItem(.separator())
        menu.addItem(lidItem)
        menu.addItem(displayItem)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "About", action: #selector(showAbout), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))
        menu.items.forEach { if $0.action != nil { $0.target = self } }

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Caffeine")
        }
        keepAwake.onChange = { [weak self] in self?.updateIcon() }
        updateIcon()

        // `kill` and friends skip applicationWillTerminate, which gives the lid back
        for number in [SIGTERM, SIGINT, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        keepAwake.stop()
    }

    // Click toggles the cup; right click or Control-click opens the menu
    @objc private func clicked() {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            updateMenu()
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else if keepAwake.isActive {
            keepAwake.stop()
        } else {
            started = .forStop(forStops.count - 1)   // indefinitely
            keepAwake.start(minutes: 0)
        }
    }

    private func updateIcon() {
        if !keepAwake.isActive { started = nil }
        // the takeaway cup means the lid really can be closed, not just that the setting is on
        let lid = keepAwake.lidSleepDisabled
        statusItem.button?.image = lid ? takeawayCupImage() : cupImage(full: keepAwake.isActive)
        statusItem.button?.toolTip = !keepAwake.isActive ? "Caffeine is off"
            : lid ? "Caffeine is on, lid can be closed" : "Caffeine is on"
        statusItem.button?.setAccessibilityValue(!keepAwake.isActive ? "Off, sleep allowed"
            : lid ? "On, sleep prevented, lid can be closed" : "On, sleep prevented")
    }

    private func updateMenu() {
        let active = keepAwake.isActive
        statusLine.isHidden = !active
        statusSeparator.isHidden = !active
        var status = keepAwake.expiry.map { "On, \(timeLeft(until: $0))" } ?? "On"
        if keepAwake.lidSleepDisabled {
            status += " - lid can be closed"
        } else if Settings.lidMode {
            status += Power.batteryIsLow ? " - lid mode paused (low battery)" : " - lid mode not working"
        }
        statusLine.title = status
        // the sliders rest where the cup is now, or where they were last used
        untilDates = untilTimes()
        let marks = untilMarks(for: untilDates)
        untilRow.setMarks(dots: marks.dots, labels: marks.labels)
        let saved = UserDefaults.standard.object(forKey: "forIndex") as? Int ?? 1
        if case .forStop(let stop)? = started {
            forRow.index = stop
        } else {
            forRow.index = min(max(saved, 0), forStops.count - 1)
        }
        var steps = 3   // about an hour ahead
        if started == .until, let expiry = keepAwake.expiry {
            steps = Int((expiry.timeIntervalSince(untilDates[0]) / (15 * 60)).rounded())
        }
        untilRow.index = min(max(steps, 0), untilSteps - 1)
        showChoices()
        lidItem.state = Settings.lidMode ? .on : .off
        displayItem.state = Settings.allowDisplaySleep ? .on : .off
        updateLoginItem()
    }

    // A slider only chooses and shows it in the title of the item above it; pressing that item starts the cup
    private func setUpSliders() {
        forRow.setMarks(dots: Array(forStops.indices), labels: forStops.enumerated().map { ($0.offset, $0.element.short) })
        forRow.onChange = { [weak self] _ in self?.showChoices() }
        untilRow.onChange = { [weak self] _ in self?.showChoices() }
    }

    // Titles, check marks and what is locked. Once the cup is on, the slider that started it stays live, so the
    // time can be changed; the other one is locked. A title with a check mark says what is on; clicking it turns the cup off.
    private func showChoices() {
        let stop = forRow.index
        let forText = forStops[stop].title
        if started == .forStop(stop) {
            let end = keepAwake.expiry.map { ", until \(clockLabel($0))" } ?? ""
            forItem.title = stop == forStops.count - 1 ? "Activated indefinitely" : "Activated for \(forText)\(end)"
            forItem.state = .on
        } else {
            forItem.title = "Activate for \(forText)"
            forItem.state = .off
        }
        forRow.valueText = forText
        forRow.slider.isEnabled = started != .until

        let untilLocked: Bool
        if case .forStop? = started { untilLocked = true } else { untilLocked = false }
        untilRow.slider.isEnabled = !untilLocked
        guard untilDates.indices.contains(untilRow.index) else { return }
        let date = untilDates[untilRow.index]
        let untilText = clockLabel(date)
        if started == .until, let expiry = keepAwake.expiry, abs(expiry.timeIntervalSince(date)) < 1 {
            untilItem.title = "Activated until \(untilText)"
            untilItem.state = .on
        } else {
            untilItem.title = "Activate until \(untilText)"
            untilItem.state = .off
        }
        untilRow.valueText = untilText
    }

    @objc private func activateFor() {
        if started == .forStop(forRow.index) {   // that is what is on: a second click turns it off
            keepAwake.stop()
            return
        }
        UserDefaults.standard.set(forRow.index, forKey: "forIndex")
        started = .forStop(forRow.index)
        keepAwake.start(minutes: forStops[forRow.index].minutes)
    }

    @objc private func activateUntil() {
        guard untilDates.indices.contains(untilRow.index) else { return }
        let date = untilDates[untilRow.index]
        if started == .until, let expiry = keepAwake.expiry, abs(expiry.timeIntervalSince(date)) < 1 {
            keepAwake.stop()   // that is what is on: a second click turns it off
            return
        }
        started = .until
        keepAwake.start(until: date)
    }

    @objc private func toggleDisplay() {
        Settings.allowDisplaySleep.toggle()
        keepAwake.apply()
    }

    @objc private func toggleLid() {
        Settings.lidMode.toggle()
        keepAwake.apply()
    }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func showAbout() {
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        let text: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                                                   .foregroundColor: NSColor.secondaryLabelColor,
                                                   .paragraphStyle: center]
        let credits = NSAttributedString(string: "Keeps your Mac awake from the menu bar.",
                                         attributes: text)
        // shows "Version 1.0.1 (202612042356)": CFBundleShortVersionString and the build time that build.sh
        // writes to CFBundleVersion
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Caffeine", .credits: credits])
        // the About panel is AppKit's own window and the only NSPanel here (status item windows aren't panels)
        if let panel = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible }) { bringToFront(panel) }
    }

    @objc private func toggleLogin() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
        } catch {
            NSLog("Login item error: \(error.localizedDescription)")
        }
        updateLoginItem()
    }

    private func updateLoginItem() {
        let status = SMAppService.mainApp.status
        loginItem.state = status == .enabled ? .on : .off
        loginItem.title = status == .requiresApproval
            ? "Launch at Login (approve in System Settings)" : "Launch at Login"
    }
}

// The menu enables items by itself, so the locked ones are switched off here
extension AppDelegate: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item === forItem { return started != .until }
        if item === untilItem, case .forStop? = started { return false }
        return true
    }
}

MainActor.assumeIsolated {
    // the app also starts itself as its own lid guard
    if CommandLine.arguments.contains(LidGuard.argument) { LidGuard.run() }

    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)   // no Dock icon
    let delegate = AppDelegate()
    app.delegate = delegate
    // NSApplication.delegate is weak: keep the delegate alive for the app's lifetime
    withExtendedLifetime(delegate) {
        app.run()
    }
}
