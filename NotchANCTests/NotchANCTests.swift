import AppKit
import Testing
@testable import NotchANC

struct ParserTests {
    // Captured from bluetoothd on macOS 27.2 (trimmed).
    let dump = "2026-11-13 15:25:46.492 Df bluetoothd[67442:cee213] [com.apple.bluetooth:CBAccessoryDaemon] Connection monitor: CBDevice 7BA4, PrNm AirPods Pro, DvF 0x25885D80407F < AACP ANC Transparency >, LsnM Transparency, LsMC 0xE < ANC Transparency AutoANC >, BTv 6.0"

    @Test func deviceDump() {
        #expect(AirPodsMonitor.parse(dump) == .transparency)
        #expect(AirPodsMonitor.parse(dump.replacingOccurrences(of: "LsnM Transparency", with: "LsnM ANC")) == .noiseCancellation)
        #expect(AirPodsMonitor.parse(dump.replacingOccurrences(of: "LsnM Transparency", with: "LsnM NoiseCancellation")) == .noiseCancellation)
        #expect(AirPodsMonitor.parse(dump.replacingOccurrences(of: "LsnM Transparency", with: "LsnM AutoANC")) == .adaptive)
        #expect(AirPodsMonitor.parse(dump.replacingOccurrences(of: "LsnM Transparency", with: "LsnM Something")) == .other)
    }

    @Test func listeningModeNumbers() {
        #expect(AirPodsMonitor.parse("bluetoothd: Listening Mode is set to 1") == .off)
        #expect(AirPodsMonitor.parse("bluetoothd: Listening Mode is set to 2") == .noiseCancellation)
        #expect(AirPodsMonitor.parse("bluetoothd: Listening Mode is set to 3") == .transparency)
        #expect(AirPodsMonitor.parse("bluetoothd: Listening Mode is set to 4") == .adaptive)
        #expect(AirPodsMonitor.parse("bluetoothd: Listening Mode is set to 9") == .other)
    }

    // The chip's menu sets a mode by the number the log reports it with.
    @Test func listeningModeNumberRoundTrips() {
        for mode in [ListeningMode.off, .noiseCancellation, .transparency, .adaptive] {
            #expect(mode.number.flatMap { ListeningMode(number: Int($0)) } == mode)
        }
        #expect(ListeningMode.other.number == nil)
    }

    @Test func receivedListenMode() {
        #expect(AirPodsMonitor.parse("Received Listen mode 0x2 as ANC from device") == .noiseCancellation)
        #expect(AirPodsMonitor.parse("Received Listen mode 0x3 as Transparency from device") == .transparency)
    }

    @Test func unrelatedLine() {
        #expect(AirPodsMonitor.parse("bluetoothd: activating connection") == nil)
    }

    // An old line, or one about AirPods paired with another device, must not turn the pill on.
    @Test func modeCountsOnlyWithHeadphones() {
        let monitor = AirPodsMonitor()
        var reported: [ListeningMode?] = []
        monitor.onChange = { reported.append($0) }
        monitor.isConnected = { false }
        monitor.report(.noiseCancellation)
        #expect(reported.isEmpty)
        monitor.isConnected = { true }
        monitor.report(.noiseCancellation)
        #expect(reported == [.noiseCancellation])
    }
}

struct NowPlayingTests {
    @Test func parse() {
        let t = Track.parse(#"{"playing":true,"title":"Somewhere Only We Know","artist":"Keane"}"#)
        #expect(t == Track(playing: true, title: "Somewhere Only We Know", artist: "Keane"))
        #expect(t?.text == "Somewhere Only We Know — Keane")
        #expect(Track.parse(#"{"playing":false,"title":"Podcast","artist":""}"#)?.text == "Podcast")
        #expect(Track.parse("{}") == nil)
        #expect(Track.parse(#"{"playing":true,"title":"","artist":"x"}"#) == nil)
    }

    @Test func position() {
        let t = Track.parse(#"{"playing":true,"title":"A","artist":"B","bundle":"com.apple.Music","elapsed":30,"duration":200,"timestamp":1000,"extra":1}"#)!
        #expect(t.bundle == "com.apple.Music" && t.duration == 200)
        #expect(t.position(at: Date(timeIntervalSince1970: 1012)) == 42)
        var paused = t
        paused.playing = false
        #expect(paused.position(at: Date(timeIntervalSince1970: 1012)) == 30)
        #expect(Track(playing: true, title: "A", artist: "").position(at: .now) == nil)
    }

    // Play/pause shows on the press: pausing stops the clock where it is, playing runs it on from there.
    @Test func toggled() {
        let t = Track(playing: true, title: "A", artist: "", elapsed: 30, duration: 200, timestamp: 1000)
        let paused = t.toggled(at: Date(timeIntervalSince1970: 1012))
        #expect(!paused.playing && paused.elapsed == 42 && paused.timestamp == 1012)
        #expect(paused.position(at: Date(timeIntervalSince1970: 1100)) == 42)
        let resumed = paused.toggled(at: Date(timeIntervalSince1970: 1100))
        #expect(resumed.playing && resumed.position(at: Date(timeIntervalSince1970: 1105)) == 47)
    }
}

struct MediaVisibilityTests {
    @Test func shows() {
        for playing in [false, true] {
            for toHeadphones in [false, true] {
                #expect(!MediaVisibility.never.shows(playing: playing, toHeadphones: toHeadphones))
                #expect(MediaVisibility.headphones.shows(playing: playing, toHeadphones: toHeadphones) == (playing && toHeadphones))
                #expect(MediaVisibility.anyOutput.shows(playing: playing, toHeadphones: toHeadphones) == playing)
                #expect(MediaVisibility.always.shows(playing: playing, toHeadphones: toHeadphones))
            }
        }
    }
}

struct GlanceTests {
    // system_profiler SPBluetoothDataType -json on macOS 27.2 (trimmed): levels come as "34%" strings.
    @Test func headphones() {
        let report = """
        {"SPBluetoothDataType":[{"device_connected":[
          {"Keyboard":{"device_minorType":"Keyboard"}},
          {"AirPods Pro":{"device_batteryLevelCase":"34%","device_batteryLevelLeft":"90%","device_batteryLevelRight":"100%"}}
        ],"device_not_connected":[{"Old Headset":{"device_batteryLevelMain":"50%"}}]}]}
        """
        let found = Glance.headphones(in: Data(report.utf8))
        #expect(found == Headphones(name: "AirPods Pro", left: 90, right: 100, charger: 34, main: nil))
        #expect(found?.level == 90)
        #expect(Glance.headphones(in: Data("{}".utf8)) == nil)
    }

    @Test func percent() {
        #expect(Glance.percent(0, of: 16) == 0)
        #expect(Glance.percent(5, of: 16) == 31)
        #expect(Glance.percent(16, of: 16) == 100)
        #expect(Glance.percent(20, of: 16) == 100)
        #expect(Glance.percent(1, of: 0) == 0)
    }

    @Test func when() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let event = { (start: TimeInterval) in NextEvent(title: "Standup", start: now.addingTimeInterval(start), end: now.addingTimeInterval(start + 1800)) }
        #expect(event(-600).when(at: now) == "Now")
        #expect(event(0).when(at: now) == "Now")
        #expect(event(30).when(at: now) == "in 1 min")
        #expect(event(12 * 60).when(at: now) == "in 12 min")
        #expect(event(59 * 60).when(at: now) == "in 59 min")
        #expect(event(60 * 60).when(at: now).hasPrefix("at "))
    }
}

struct CountdownTests {
    @Test func text() {
        #expect(Countdown.text(remaining: 25 * 60) == "25:00")
        #expect(Countdown.text(remaining: 59.2) == "1:00")
        #expect(Countdown.text(remaining: 0.4) == "0:01")
        #expect(Countdown.text(remaining: -3) == "0:00")
        #expect(Countdown.text(remaining: 3899) == "1:04:59")
    }
}

struct ClipboardTests {
    @Test func adding() {
        func adding(_ text: String, to texts: [String]) -> [String] {
            Clipboard.adding(Copy(text: text), to: texts.map(Copy.init(text:))).map(\.text)
        }
        #expect(adding("b", to: ["a"]) == ["b", "a"])
        #expect(adding("a", to: ["b", "a"]) == ["a", "b"])
        #expect(adding(" \n", to: ["a"]) == ["a"])
        let full = (1...Clipboard.limit).map(String.init)
        #expect(adding("new", to: full) == ["new"] + full.dropLast())
    }
}

struct ShortcutTests {
    @Test func stored() {
        let shortcut = Shortcut(keyCode: 9, modifiers: 6144, label: "⌃⌥V")
        #expect(shortcut.stored == "9,6144,⌃⌥V")
        #expect(Shortcut(stored: shortcut.stored) == shortcut)
        #expect(Shortcut(stored: "43,256,⌘,") == Shortcut(keyCode: 43, modifiers: 256, label: "⌘,"))
        #expect(Shortcut(stored: "") == nil && Shortcut(stored: "9,6144") == nil && Shortcut(stored: "x,1,A") == nil)
    }
}

struct ClipboardHistoryTests {
    @Test func savedAndLoaded() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (a, b, c) = (Copy(text: "a"), Copy(text: "b"), Copy(text: "c"))
        var items: [Copy] = []
        for copy in [a, b, c] {
            let old = items
            items = Clipboard.adding(copy, to: items)
            Clipboard.saveHistory(items, replacing: old, in: folder)
        }
        #expect(Clipboard.loadHistory(from: folder).map(\.text) == ["c", "b", "a"])
        // b pinned, then unpinned: it leaves the history and comes back on top with the same id.
        Clipboard.saveHistory([c, a], replacing: items, in: folder)
        Clipboard.saveHistory([b, c, a], replacing: [c, a], in: folder)
        let loaded = Clipboard.loadHistory(from: folder)
        #expect(loaded.map(\.text) == ["b", "c", "a"])
        #expect(loaded.first?.id == b.id)
        Clipboard.saveHistory([], replacing: [b, c, a], in: folder)
        #expect(Clipboard.loadHistory(from: folder).isEmpty)
    }
}

struct ClipboardPinTests {
    @Test func togglingPin() {
        let a = Copy(text: "a"), b = Copy(text: "b"), c = Copy(text: "c"), x = Copy(text: "x")
        let pinned = Clipboard.togglingPin(b, pinned: [x], items: [a, b, c])
        #expect(pinned.pinned.map(\.text) == ["x", "b"] && pinned.items.map(\.text) == ["a", "c"])
        let unpinned = Clipboard.togglingPin(x, pinned: [x, b], items: [a, c])
        #expect(unpinned.pinned.map(\.text) == ["b"] && unpinned.items.map(\.text) == ["x", "a", "c"])
    }
}

struct ClipboardKindTests {
    @Test func kind() {
        #expect(Clipboard.kind(of: "https://example.com/docs") == .link)
        #expect(Clipboard.kind(of: " http://example.com\n") == .link)
        #expect(Clipboard.kind(of: "see https://example.com") == .text)
        #expect(Clipboard.kind(of: "mailto:someone") == .text)
        #expect(Clipboard.kind(of: "#0A84FF") == .color(NSColor(hex: "#0A84FF")!))
        #expect(Clipboard.kind(of: "Meeting moved to 3 pm") == .text)
    }

    @Test func kindOfCopy() {
        let rich = Copy(items: [["public.utf8-plain-text": Data("Hi".utf8), "public.rtf": Data("{\\rtf1 Hi}".utf8)]])
        #expect(Clipboard.kind(of: rich) == .rich && rich.isRich && rich.text == "Hi")
        let rtfOnly = Copy(items: [["public.rtf": Data("{\\rtf1 Hello}".utf8)]])   // copied with no plain text beside it
        #expect(rtfOnly.text == "Hello" && rtfOnly.isRich)
        let file = Copy(items: [["public.file-url": URL(fileURLWithPath: "/tmp/Report.pdf").dataRepresentation]])
        #expect(Clipboard.kind(of: file) == .files && file.title == "Report.pdf")
        #expect(Clipboard.kind(of: Copy(text: "https://example.com")) == .link && !Copy(text: "x").isRich)
    }

    // The richest format Quick Look can show: an image over its text, rich text over plain, none for an empty copy.
    @Test func previewFormat() {
        let rich = Copy(items: [["public.utf8-plain-text": Data("Hi".utf8), "public.rtf": Data("{\\rtf1 Hi}".utf8)]])
        #expect(Clipboard.previewFormat(of: rich)?.ext == "rtf")
        #expect(Clipboard.previewFormat(of: Copy(text: "plain"))?.ext == "txt")
        let image = Copy(items: [["public.png": Data([0x89]), "public.utf8-plain-text": Data("name".utf8)]])
        #expect(Clipboard.previewFormat(of: image)?.ext == "png")
        #expect(Clipboard.previewFormat(of: Copy(items: [])) == nil)
    }

    @Test func previewName() {
        #expect(Clipboard.previewName(of: Copy(text: "\n  Notes: a/b\nsecond line")) == "Notes- a-b")
        #expect(Clipboard.previewName(of: Copy(text: String(repeating: "x", count: 80))).count == 60)
        #expect(Clipboard.previewName(of: Copy(text: " ")) == "Copy")
    }
}

struct ShelfTests {
    @Test func adding() {
        let a = URL(fileURLWithPath: "/tmp/a.pdf"), b = URL(fileURLWithPath: "/tmp/b.png")
        #expect(Shelf.adding([b], to: [a]) == [a, b])
        #expect(Shelf.adding([a, b, b], to: [a]) == [a, b])
    }
}

struct ColorTests {
    @Test func hexRoundTrip() {
        for hex in ["#FF9F0A", "#0A84FF", "#000000", "#FFFFFF"] { #expect(NSColor(hex: hex)?.hex == hex) }
        #expect(NSColor(hex: "FF9F0A") == nil && NSColor(hex: "#GGGGGG") == nil && NSColor(hex: "") == nil)
    }
}

struct ShakeTests {
    // Feeds sideways positions a fixed time apart; true if any of them completed a shake.
    func shakes(_ xs: [CGFloat], every step: TimeInterval) -> Bool {
        var shake = Shake()
        return xs.enumerated().map { shake.add($1, at: Double($0) * step) }.contains(true)
    }

    @Test func quickTurnsShake() {
        // Three sweeps of 60pt back and forth, each over three moves 30 ms apart.
        #expect(shakes([0, 20, 40, 60, 40, 20, 0, 20, 40, 60, 40, 20, 0], every: 0.03))
    }

    @Test func steadyDragDoesNot() {
        #expect(!shakes(Array(stride(from: 0, through: 600, by: 20)), every: 0.03))
    }

    @Test func jitterDoesNot() {
        #expect(!shakes([0, 8, 0, 8, 0, 8, 0, 8, 0, 8], every: 0.03))   // turns, but under the 24pt reach
    }

    @Test func slowTurnsDoNot() {
        #expect(!shakes([0, 60, 0, 60, 0, 60, 0], every: 0.4))   // three turns, spread over more than 0.6 s
    }
}

struct LayoutTests {
    let screen = NSRect(x: 0, y: 0, width: 2056, height: 1329)

    // 14" MacBook Pro, measured: 2056pt wide, 38pt inset, 918pt auxiliary areas, a 220pt notch.
    @Test func notch() {
        let l = PillLayout(screen: screen, topInset: 38,
                           leftAux: NSRect(x: 0, y: 1291, width: 918, height: 38),
                           rightAux: NSRect(x: 1138, y: 1291, width: 918, height: 38), barHeight: 24)
        #expect(l.hasCutout && l.middle == 220 && l.cutoutName == "notch")
        #expect(l.bar == NSRect(x: 918 - 52, y: 1291, width: 52 + 220 + 52, height: 38))
        #expect(l.open == NSRect(x: 1028 - 300, y: 1291, width: 600, height: 38))
    }

    // Files carried here call the shelf: the notch and its reach, up to the top edge; not the menu bar beside it.
    @Test func onBar() {
        let l = PillLayout(screen: screen, topInset: 38,
                           leftAux: NSRect(x: 0, y: 1291, width: 918, height: 38),
                           rightAux: NSRect(x: 1138, y: 1291, width: 918, height: 38), barHeight: 24)
        #expect(l.isOnBar(NSPoint(x: 1028, y: 1329)))
        #expect(l.isOnBar(NSPoint(x: 918 - 52, y: 1291)))
        #expect(!l.isOnBar(NSPoint(x: 800, y: 1310)))
        #expect(!l.isOnBar(NSPoint(x: 1028, y: 1290)))
    }

    @Test func island() {
        let l = PillLayout(screen: screen, topInset: 38,
                           leftAux: NSRect(x: 0, y: 1291, width: 978, height: 38),
                           rightAux: NSRect(x: 1078, y: 1291, width: 978, height: 38), barHeight: 24)
        #expect(l.middle == 100 && l.cutoutName == "Dynamic Island")
        #expect(l.bar.minX == CGFloat(978 - 52) && l.bar.width == 204)
        #expect(l.open.midX == 1028)
    }

    // Built-in display placed right of a primary external one, cutout off the screen's midpoint.
    @Test func offCentreOnSecondaryScreen() {
        let l = PillLayout(screen: NSRect(x: 3440, y: 0, width: 2000, height: 1300), topInset: 38,
                           leftAux: NSRect(x: 3440, y: 1262, width: 800, height: 38),
                           rightAux: NSRect(x: 4440, y: 1262, width: 1000, height: 38), barHeight: 24)
        #expect(l.middle == 200)
        #expect(l.bar.minX == CGFloat(3440 + 800 - 52))
        #expect(l.bar.maxX == CGFloat(4440 + 52))
        #expect(l.open.midX == 4340)
    }

    // No cutout: a bar centred in the menu bar, at most 386pt wide, opening to the card's width.
    @Test func noCutout() {
        let l = PillLayout(screen: NSRect(x: 0, y: 0, width: 3440, height: 1440), topInset: 0,
                           leftAux: .zero, rightAux: .zero, barHeight: 24)
        #expect(!l.hasCutout && l.cutoutName == nil)
        #expect(l.bar == NSRect(x: 1720 - 193, y: 1416, width: 386, height: 24))
        #expect(l.open == NSRect(x: 1720 - 300, y: 1416, width: 600, height: 24))
    }

    @Test func pushedToTop() {
        let screen = NSRect(x: 2560, y: -200, width: 2056, height: 1329)
        #expect(PillLayout.isPushedToTop(NSPoint(x: 3000, y: 1128), of: screen))
        #expect(!PillLayout.isPushedToTop(NSPoint(x: 3000, y: 1100), of: screen))
        #expect(!PillLayout.isPushedToTop(NSPoint(x: 100, y: 1128), of: screen))
        #expect(!PillLayout.isPushedToTop(NSPoint(x: 3000, y: 1900), of: screen))   // on a display placed above this one
    }

    // The list beside the preview is six rows tall (a row is 30, a gap 6), so an image in the preview has room.
    @Test func clipList() {
        #expect(PillLayout.clipList == 210)
    }

    // Without a cutout the bar hugs its content (16 edge, 20 icon, 12 gap) and stops growing at the widest text.
    @Test func barWidth() {
        #expect(PillLayout.barWidth(text: nil, trailing: nil) == 52)
        #expect(PillLayout.barWidth(text: 100, trailing: nil) == 164)
        #expect(PillLayout.barWidth(text: 100, trailing: 20) == 196)
        #expect(PillLayout.barWidth(text: nil, trailing: 32) == 96)
        #expect(PillLayout.barWidth(text: 1000, trailing: 20) == PillLayout.maxBar)
    }
}
