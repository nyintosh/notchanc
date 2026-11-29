// The quick timer and the focus session: one countdown at a time, started from the card's Timer tile.
// A focus session also runs the Shortcuts picked in Settings when it starts and when it ends,
// since macOS has no API to switch Focus.

import AppKit

struct Session: Equatable {
    var end: Date
    var focus: Bool
}

final class Countdown: ObservableObject {
    static let presetKeys = ["timerFirst", "timerSecond", "timerThird"]   // the tile's three lengths, in minutes
    static let presetDefaults = [5, 15, 25]
    static let presetRange = 1...180
    static let focusMinutesKey = "focusMinutes"
    static let focusLengths = [25, 50]
    static let startShortcutKey = "focusStartShortcut"
    static let endShortcutKey = "focusEndShortcut"
    private static let sound = NSSound.Name("Glass")
    private static let chimes = 3   // a second apart: one is easy to miss under music
    private static let pulse: TimeInterval = 60   // how long the pill moves before it holds still

    @Published private(set) var session: Session?
    @Published private(set) var rang = false   // finished, and the card not opened since
    @Published private(set) var ringing = false   // the first minute after it finished: the pill pulses
    private var rings = 0   // counts endings, so a minute's wait stops only its own pulse
    var onChange: (() -> Void)?
    private var timer: Timer?

    // The pill stays up while there is something to count or to tell.
    var isActive: Bool { session != nil || rang }

    func start(minutes: Int, focus: Bool) {
        stop()
        let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
        session = Session(end: end, focus: focus)
        rang = false
        timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.ring() }
        RunLoop.main.add(timer!, forMode: .common)
        if focus { Self.run(shortcut: Self.startShortcutKey) }
        onChange?()
    }

    func startFocus() { start(minutes: UserDefaults.standard.integer(forKey: Self.focusMinutesKey), focus: true) }

    func cancel() {
        stop()
        onChange?()
    }

    // Opening the card is how the user answers the bell.
    func seen() {
        guard rang else { return }
        rang = false
        ringing = false
        NSSound(named: Self.sound)?.stop()
        onChange?()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if session?.focus == true { Self.run(shortcut: Self.endShortcutKey) }
        session = nil
    }

    // Chimes until the card is opened, at most three times; the pill pulses for a minute, then holds still.
    private func ring() {
        stop()
        rang = true
        ringing = true
        rings += 1
        let ring = rings
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pulse) { [weak self] in
            if self?.rings == ring { self?.ringing = false }   // not a later timer's ringing
        }
        for chime in 0..<Self.chimes {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(chime)) { [weak self] in
                guard self?.rang == true, let sound = NSSound(named: Self.sound) else { return }
                sound.stop()   // the named sound is one shared object; start it over
                sound.play()
            }
        }
        onChange?()
    }

    private static func run(shortcut key: String) {
        guard let name = UserDefaults.standard.string(forKey: key), !name.isEmpty else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["run", name]
        try? p.run()
    }

    // The user's Shortcuts by name, for the pickers in Settings.
    static func shortcuts() -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["list"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let names = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return names.split(separator: "\n").map(String.init).sorted()
    }

    // "24:59", or "1:04:59" from an hour up; a second that has started still shows.
    static func text(remaining: TimeInterval) -> String {
        let s = max(0, Int(remaining.rounded(.up)))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
