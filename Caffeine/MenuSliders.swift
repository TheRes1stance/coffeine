import Cocoa

// What the "Activate for" slider offers, one stop each. 0 minutes = indefinitely.
let forStops: [(minutes: Int, title: String, short: String)] = [
    (30, "30 minutes", "30m"), (60, "1 hour", "1h"), (120, "2 hours", "2h"), (240, "4 hours", "4h"),
    (480, "8 hours", "8h"), (720, "12 hours", "12h"), (0, "Indefinitely", "∞"),
]

// The "Activate until" slider: round clock times, every quarter of an hour for the next 12 hours,
// the first one at least 5 minutes away.
let untilSteps = 48

func untilTimes(from now: Date = Date()) -> [Date] {
    let quarter: TimeInterval = 15 * 60
    let first = ((now.timeIntervalSinceReferenceDate + 5 * 60) / quarter).rounded(.up) * quarter
    return (0..<untilSteps).map { Date(timeIntervalSinceReferenceDate: first + Double($0) * quarter) }
}

// Dots at every full hour of the "until" slider, labels at every third hour: "12:00 · 15:00 · 18:00 · 21:00"
func untilMarks(for dates: [Date]) -> (dots: [Int], labels: [(index: Int, text: String)]) {
    var dots: [Int] = []
    var labels: [(index: Int, text: String)] = []
    for (index, date) in dates.enumerated() {
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        guard time.minute == 0 else { continue }
        dots.append(index)
        if (time.hour ?? 1) % 3 == 0 { labels.append((index, date.formatted(date: .omitted, time: .shortened))) }
    }
    return (dots, labels)
}

// "6:45 PM" or "18:45" by the system's habit, with "tomorrow" in front after midnight
func clockLabel(_ date: Date, now: Date = Date()) -> String {
    let time = date.formatted(date: .omitted, time: .shortened)
    return Calendar.current.isDate(date, inSameDayAs: now) ? time : "tomorrow \(time)"
}

// Dots under a slider, one per stop. They take no clicks.
private final class TickDots: NSView {
    var positions: [CGFloat] = []   // x of each dot

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.setFill()
        for x in positions {
            NSBezierPath(ovalIn: NSRect(x: x - 1, y: bounds.midY - 1, width: 2, height: 2)).fill()
        }
    }
}

// A menu row with a slider and, if asked for, room under it for dots and labels at its stops (see setMarks).
// The slider only chooses: the menu item above it, which shows the choice in its title, starts the cup.
// The slider always sits on a whole step.
final class SliderRow: NSView {
    static let width: CGFloat = 284   // as wide as the menu, so the slider lines up with the item texts

    let slider = NSSlider()
    var onChange: @MainActor (Int) -> Void = { _ in }   // while dragging
    private let steps: Int
    private var marks: [NSView] = []

    var index: Int {
        get { Int(slider.doubleValue.rounded()) }
        set { slider.doubleValue = Double(newValue) }
    }

    // read out by VoiceOver
    var valueText: String = "" {
        didSet { slider.setAccessibilityValueDescription(valueText) }
    }

    init(title: String, steps: Int, hasMarks: Bool) {
        self.steps = steps
        let sliderY: CGFloat = hasMarks ? 16 : 4
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: sliderY + 30 + 2))

        slider.frame = NSRect(x: 24, y: sliderY, width: Self.width - 24 - 12, height: 30)
        slider.minValue = 0
        slider.maxValue = Double(steps - 1)
        slider.isContinuous = true
        slider.trackFillColor = .controlAccentColor   // not grey, although the app isn't the active one
        slider.refusesFirstResponder = true           // no focus ring on the knob
        slider.focusRingType = .none
        // The slider is a plain one: a slider with tick marks was not draggable in the menu. The dots and labels
        // are drawn by setMarks, and moved() snaps the value to a stop.
        slider.target = self
        slider.action = #selector(moved)
        slider.setAccessibilityLabel(title)
        addSubview(slider)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // Dots and labels under the given stops; replaces the earlier ones
    func setMarks(dots: [Int], labels: [(index: Int, text: String)]) {
        marks.forEach { $0.removeFromSuperview() }
        marks = []
        // the knob's centre travels half a knob in from each end of the slider
        let knobRadius: CGFloat = 10
        let travel = slider.frame.width - 2 * knobRadius
        func stopX(_ stop: Int) -> CGFloat {
            slider.frame.minX + knobRadius + travel * CGFloat(stop) / CGFloat(steps - 1)
        }
        let dotView = TickDots(frame: NSRect(x: 0, y: slider.frame.minY, width: Self.width, height: 8))
        dotView.positions = dots.map(stopX)
        addSubview(dotView, positioned: .below, relativeTo: slider)
        marks.append(dotView)
        for (stop, text) in labels {
            let label = NSTextField(labelWithString: text)
            label.font = .systemFont(ofSize: 10)
            label.textColor = .secondaryLabelColor
            label.alignment = .center
            label.frame = NSRect(x: stopX(stop) - 28, y: 1, width: 56, height: 13)
            addSubview(label)
            marks.append(label)
        }
    }

    @objc private func moved() {
        index = index   // snap to a whole step
        onChange(index)
    }
}
