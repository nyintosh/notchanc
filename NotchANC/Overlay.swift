// The pill around the camera cutout (notch or Dynamic Island), one per selected display, washed in its state's colour:
// AirPods Noise Cancellation on, or Now Playing while it's off.
// Collapsed, the playing app's icon (or the state's, with no track) sits on the left and the visualizer on the right;
// without a cutout the track's text sits between them and the bar hugs it.
// Hovering opens one card: status chips (Noise Cancellation, where sound is going), the Now Playing player when
// there is a track, and tiles of things worth a glance, the quick timer among them. Tabs in the status row turn
// the card into the file shelf or the clipboard history; a keyboard shortcut opens either from any app.
// The collapsed pill's icons travel into the card, and the visualizer rides its edge.
// While another app is full screen on a display, its pill stays out of sight until the pointer is pushed to the top.

import Cocoa
import QuickLookThumbnailing
import QuickLookUI
import SwiftUI
import UniformTypeIdentifiers

// Swatches offered in Settings; any other colour comes from the colour picker.
let presets: [(name: String, hex: String)] = [
    ("Orange", "#FF9F0A"), ("Yellow", "#FFD60A"), ("Green", "#30D158"), ("Mint", "#63E6E2"), ("Teal", "#40C8E0"),
    ("Blue", "#0A84FF"), ("Indigo", "#5E5CE6"), ("Purple", "#BF5AF2"), ("Pink", "#FF375F"), ("Red", "#FF453A"),
    ("Monochrome", "#E5E5E5"),
]

// Menu bar icon choices while Noise Cancellation is off; the first is the default.
let menuBarIcons = ["airpodspro", "airpods", "headphones", "beats.headphones", "ear.fill",
                    "moon.fill", "waveform", "music.note", "speaker.wave.2.fill", "sparkles"]

// Each state has its own colour and icon, stored in UserDefaults (registered at launch).
enum PillMode: CaseIterable {
    case anc, media

    var label: String { self == .anc ? "Noise Cancellation" : "Now Playing" }
    var colorKey: String { self == .anc ? "ancColor" : "mediaColor" }
    var iconKey: String { self == .anc ? "ancIcon" : "mediaIcon" }
    var defaults: [String: Any] {
        self == .anc ? [colorKey: "#FF9F0A", iconKey: "moon.fill"] : [colorKey: "#0A84FF", iconKey: "music.note.list"]
    }
    // ANC: quiet, blocked out. Media: something playing.
    var icons: [String] {
        self == .anc
            ? ["moon.fill", "moon.zzz.fill", "waveform.slash", "shield.lefthalf.filled", "ear.badge.waveform",
               "headphones", "airpodspro", "speaker.slash.fill", "bell.slash.fill", "leaf.fill"]
            : ["music.note.list", "music.note", "music.quarternote.3", "play.fill", "play.circle",
               "waveform", "speaker.wave.2.fill", "headphones", "hifispeaker.fill", "radio.fill"]
    }

    var color: NSColor { NSColor(hex: UserDefaults.standard.string(forKey: colorKey) ?? "") ?? .systemOrange }
    var icon: String { UserDefaults.standard.string(forKey: iconKey) ?? "" }
}

extension NSColor {
    convenience init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hex: String {
        let c = usingColorSpace(.sRGB) ?? self
        let byte = { (x: CGFloat) in Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }
}

// Where the pill goes on one screen. macOS reports a notch and a Dynamic Island the same way:
// a top safe-area inset plus the unobscured areas left and right of the camera.
struct PillLayout: Equatable {
    static let edge: CGFloat = 16   // from the pill's end to its icon
    static let icon: CGFloat = 20
    static let gap: CGFloat = 12    // between an icon and the text
    static let wing = 2 * edge + icon   // the pill's reach each side of a cutout
    static let maxText: CGFloat = 290
    static let maxBar = 2 * (edge + icon + gap) + maxText   // the widest bar on a display without a cutout
    static let cardWidth: CGFloat = 600   // wide and short: the pill spreads sideways as it opens

    let bar: NSRect    // the collapsed pill at its widest, screen coordinates
    let open: NSRect   // the bar once the pill has opened, screen coordinates
    let middle: CGFloat     // the cutout's width (0 without one)
    let hasCutout: Bool

    init(screen: NSRect, topInset: CGFloat, leftAux: NSRect, rightAux: NSRect, barHeight: CGFloat) {
        hasCutout = topInset > 0 && !leftAux.isEmpty && !rightAux.isEmpty
        let h = hasCutout ? topInset : barHeight
        if hasCutout {
            // Widths, not midX: correct for any cutout size or position.
            middle = screen.width - leftAux.width - rightAux.width
            bar = NSRect(x: screen.minX + leftAux.width - Self.wing, y: screen.maxY - h, width: 2 * Self.wing + middle, height: h)
        } else {
            middle = 0
            bar = NSRect(x: screen.midX - Self.maxBar / 2, y: screen.maxY - h, width: Self.maxBar, height: h)
        }
        let width = max(bar.width, Self.cardWidth)
        open = NSRect(x: bar.midX - width / 2, y: bar.minY, width: width, height: h)
    }

    static let clipRow: CGFloat = 30    // one copy in the clipboard tab
    static let clipGap: CGFloat = 6
    static let clipRows = 6             // shown before the list scrolls
    static let clipHeader: CGFloat = 16 // "Recent", "Pinned" and "Earlier" over their rows
    static let clipLatest = 2           // the newest copies, listed above the pinned ones
    // The clipboard's and the shelf's list, beside the preview: six rows tall, so an image has room; past that it scrolls.
    static let clipList = CGFloat(clipRows) * clipRow + CGFloat(clipRows - 1) * clipGap

    // The pointer pressed against the top edge of a screen, the gesture that brings the menu bar back in full screen.
    // A pointer on another display placed above this one is higher still, and doesn't count.
    static func isPushedToTop(_ mouse: NSPoint, of screen: NSRect) -> Bool {
        mouse.y >= screen.maxY - 2 && mouse.y <= screen.maxY && mouse.x >= screen.minX && mouse.x < screen.maxX
    }

    // The pointer on the collapsed pill's spot, the cutout and its reach, up to the very top edge.
    func isOnBar(_ mouse: NSPoint) -> Bool {
        mouse.x >= bar.minX && mouse.x < bar.maxX && mouse.y >= bar.minY && mouse.y <= bar.maxY
    }

    // Without a cutout the bar hugs what it holds: the icon, the text if any, and the mark on the right if any.
    static func barWidth(text: CGFloat?, trailing: CGFloat?) -> CGFloat {
        edge + icon + (text.map { gap + min($0, maxText) } ?? 0) + (trailing.map { gap + $0 } ?? 0) + edge
    }

    // ponytail: guesses by width since no API names the cutout; Island Macs ship narrower than every notch (~180pt+).
    var cutoutName: String? { hasCutout ? (middle < 150 ? "Dynamic Island" : "notch") : nil }
}

// The pointer shaken sideways: a few quick turns back and forth. Shaking files while dragging them calls the shelf.
struct Shake {
    static let turns = 3                       // direction changes that make a shake
    static let within: TimeInterval = 0.6      // all of them inside this time
    static let reach: CGFloat = 24             // the least sideways travel between turns, so a jittery hand isn't one

    private var turned: [TimeInterval] = []
    private var last: CGFloat?
    private var start: CGFloat = 0             // where the current sweep began
    private var direction: CGFloat = 0         // -1 left, 1 right, 0 not yet known

    // Each pointer position as it comes; true once the last moves make a shake.
    mutating func add(_ x: CGFloat, at time: TimeInterval) -> Bool {
        defer { last = x }
        guard let last, x != last else { return false }
        let heading: CGFloat = x > last ? 1 : -1
        if heading != direction {
            if direction != 0, abs(last - start) >= Self.reach { turned.append(time) }
            direction = heading
            start = last
        }
        turned.removeAll { time - $0 > Self.within }
        return turned.count >= Self.turns
    }
}

extension NSScreen {
    func pillLayout() -> PillLayout {
        PillLayout(screen: frame, topInset: safeAreaInsets.top,
                   leftAux: auxiliaryTopLeftArea ?? .zero, rightAux: auxiliaryTopRightArea ?? .zero,
                   barHeight: NSStatusBar.system.thickness)
    }

    // The screen the pointer is on, where a window opened from the pill or the menu belongs.
    static var underPointer: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }

    // Puts a window in the middle of this screen's usable area (`NSWindow.center()` sits higher, on the main screen).
    func centre(_ window: NSWindow) {
        window.layoutIfNeeded()   // a SwiftUI window takes its size at its first layout
        let area = visibleFrame, size = window.frame.size
        window.setFrameOrigin(NSPoint(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded()))
    }

    var displayID: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }

    // Stable across reboots and reconnects, unlike the display ID.
    var uuid: String {
        let id = displayID
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "\(id)" }
        return CFUUIDCreateString(nil, u) as String
    }
}

final class NotchOverlay {
    private var pills: [Pill] = []
    private var monitors: [Any] = []
    private var shown: PillMode?   // what the pills show; outlives `mode` while the pointer holds the player open
    private let tap = AudioTap()
    private let glance = Glance()
    let countdown = Countdown()
    private let shelf = Shelf()
    private let clipboard = Clipboard()

    private var spaces: Any?
    private var motion: Any?
    private var missionControl: Timer?
    private var inMissionControl = false
    private var drags: [Any] = []

    init() {
        clipboard.start()   // copies are gathered whether or not a pill is showing
        // Entering, leaving or switching to a full-screen app changes the active space.
        spaces = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                                                    object: nil, queue: .main) { [weak self] _ in
            self?.findFullScreen()
            // The system finishes arranging a full-screen display's windows after this notice; look once more.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.findFullScreen() }
        }
        // Each pill reads Reduce Motion when it's made; turning it on or off makes them again.
        motion = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                                                    object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        // Drags are watched even with no pill up, so files carried to the notch or shaken can call the shelf.
        drags = [NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in self?.hover() },
                 NSEvent.addLocalMonitorForEvents(matching: .leftMouseDragged) { [weak self] e in self?.hover(); return e }]
            .compactMap { $0 }
    }

    // How the system shows that an app is full screen on a display, split views included: without a cutout the
    // menu bar's window is gone; beside a cutout it stays, under a cover as wide as the display. The pill then
    // waits out of sight; hover() brings it back while the pointer is pushed to the top.
    // ponytail: read from the window list because no public API names full-screen displays. If a macOS version
    // arranges these windows differently, the pill simply shows in full screen as it did before.
    private func findFullScreen() {
        // ponytail: the undocumented global setting behind "hide the menu bar on the desktop". With it on, a missing
        // menu bar says nothing, so those users keep the pill everywhere, as before. If Apple renames the key,
        // their pill would follow the menu bar instead.
        let hiddenOnDesktop = UserDefaults.standard.bool(forKey: "_HIHideMenuBar")
        let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).map {
            (layer: $0[kCGWindowLayer as String] as? Int32, owner: $0[kCGWindowOwnerName as String] as? String,
             bounds: ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero)
        }
        let menuBars = windows.filter { $0.layer == CGWindowLevelForKey(.mainMenuWindow) && $0.owner == "Window Server" }
        let covers = windows.filter { $0.layer == CGWindowLevelForKey(.statusWindow) }
        for p in pills {
            let display = p.displayBounds
            p.inFullScreen = !hiddenOnDesktop
                && (!menuBars.contains { $0.bounds.intersects(display) }
                    || covers.contains { $0.bounds.minY == display.minY && $0.bounds.width == display.width })
        }
        hover()
    }

    // Mission Control and App Exposé hide the pill until they close. Nothing announces them, so while a pill is shown
    // the window list is read twice a second for the shield the system lays over a whole display under them.
    // ponytail: read from the window list because no public API or notice marks Mission Control (the Dock's
    // Accessibility notices stopped once WindowManager drew it). If a macOS version draws it differently, the pill
    // shows in Mission Control as it did before.
    private func findMissionControl() {
        let shields = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).filter {
            $0[kCGWindowOwnerName as String] as? String == "WindowManager"
                && $0[kCGWindowLayer as String] as? Int32 == CGWindowLevelForKey(.utilityWindow)
        }.map { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero }
        let open = pills.contains { p in shields.contains { $0 == p.displayBounds } }
        guard open != inMissionControl else { return }
        inMissionControl = open
        hover()
    }
    var hiddenDisplays: Set<String> = []
    var menu: NSMenu?   // right-click menu, the same one the menu bar icon shows
    var onCommand: ((MediaCommand) -> Void)?
    var onOpen: (() -> Void)?   // clicking the player's icon or title
    var onSummon: (() -> Void)?   // a shortcut, or files carried to a notch or shaken, want the pill up, or no longer do
    private(set) var summoned = false
    private var shake = Shake()
    private var shook = false        // files being dragged were shaken or reached a notch: the shelf opens on the pointer's screen until the drag ends
    private var shookUp = false      // and that brought the pill up, so the drag's end lets it go
    var output = Output(name: "", headphones: false) {
        didSet { if output != oldValue { pills.forEach { $0.setOutput(output) } } }
    }
    var listening: ListeningMode? {   // nil while unknown: no headphones, or detection off
        didSet { if listening != oldValue { pills.forEach { $0.setListening(listening) } } }
    }
    var track: Track? {
        didSet {
            if track != oldValue { pills.forEach { $0.setTrack(track) } }
            listen()
            watch()
        }
    }

    // The visualizer hears the Mac's output only while a pill shows something playing.
    private func listen() { tap.isRunning = shown != nil && track?.playing == true }

    // The readings are taken while a pill is open, for the tiles, or shows nothing loaded, for the bar's readings.
    private func watch() {
        let open = pills.contains(where: \.expanded)
        glance.isWatching = open || (shown == .media && track == nil)
        if open { countdown.seen() }
    }

    // nil hides the pill. Switching between ANC and media rebuilds it in the new colour.
    var mode: PillMode? { didSet { update() } }

    func refresh() { if let shown { show(shown, animated: false) } }

    // A timer starting, ringing or being seen can change whether a pill over a full-screen app shows.
    func timerChanged() { hover() }

    // Pausing from the player ends media mode; the pill waits for the pointer to leave, so Play stays in reach.
    private func update() {
        guard mode != shown else { return }
        if let mode {
            show(mode, animated: shown == nil)
        } else if !pills.contains(where: \.expanded) {
            hide()
        }
    }

    private func hide() {
        shown = nil
        listen()
        glance.isWatching = false
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        missionControl?.invalidate()
        missionControl = nil
        inMissionControl = false
        let old = pills
        pills = []
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            old.forEach { $0.window.animator().alphaValue = 0 }
        }, completionHandler: { old.forEach { $0.close() } })
    }

    private func show(_ mode: PillMode, animated: Bool) {
        shown = mode
        listen()
        let open = Set(pills.filter(\.expanded).map(\.uuid))
        pills.forEach { $0.close() }
        pills = NSScreen.screens.filter { !hiddenDisplays.contains($0.uuid) }.map {
            Pill(screen: $0, mode: mode, color: mode.color, track: track, output: output, listening: listening, expanded: open.contains($0.uuid), menu: menu, tap: tap, glance: glance, countdown: countdown, shelf: shelf, clipboard: clipboard,
                 onCommand: { [weak self] in self?.onCommand?($0) }, onOpen: { [weak self] in self?.onOpen?() },
                 onDismiss: { [weak self] in self?.finish() }, onPaste: { [weak self] in self?.paste($0, plain: $1) })
        }
        findFullScreen()
        for p in pills {
            p.window.alphaValue = animated || !p.visible ? 0 : 1
            p.window.orderFrontRegardless()
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.3
                pills.filter(\.visible).forEach { $0.window.animator().alphaValue = 1 }
            }
        }
        if missionControl == nil {
            missionControl = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.findMissionControl() }
        }
        if monitors.isEmpty {
            // Mouse monitors need no permission, and the pill keeps ignoring clicks. Drags have their own, always on.
            monitors = [NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in self?.hover() },
                        NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] e in self?.hover(); return e },
                        // A card opened by shortcut closes on Esc, or on a click anywhere else. ⌘K, and the keys of the
                        // Actions list while it's open, go to the card taking the keyboard.
                        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
                            // A click in Quick Look is a click in the card's own preview, not elsewhere.
                            if self?.pills.contains(where: \.held) == true, !QuickLook.shared.isOpen { self?.dismiss() }
                        },
                        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                            // While Quick Look shows, the card's keys are its: Space or Esc closes it, the arrows step.
                            if QuickLook.shared.isOpen, self?.pills.contains(where: { $0.held || $0.window.isKeyWindow }) == true {
                                switch e.keyCode {
                                case 49, 53: QuickLook.shared.close()
                                case 123, 126: QuickLook.shared.step(-1)
                                case 124, 125: QuickLook.shared.step(1)
                                default: return e
                                }
                                return nil
                            }
                            guard let pill = self?.pills.first(where: { $0.held || $0.window.isKeyWindow }) else { return e }
                            if pill.handleActionKey(e) { return nil }
                            guard e.keyCode == 53, pill.held else { return e }
                            self?.dismiss()
                            return nil
                        }]
                .compactMap { $0 }
        }
        watch()
    }

    // A keyboard shortcut: open the card on that tab, on the screen the pointer is on, and keep it open with the
    // search field ready. The same shortcut again closes it; the other one switches tabs.
    func summon(_ part: CardPart) {
        guard UserDefaults.standard.bool(forKey: part.rawValue) else { return }   // that tab is turned off
        let tab: CardTab = part == .shelf ? .shelf : .clipboard
        if let held = pills.first(where: \.held) {
            if held.tab == tab { dismiss() } else { held.hold(tab) }
            return
        }
        summoned = true
        onSummon?()   // shows the pill if nothing else had it up
        let mouse = NSEvent.mouseLocation
        guard let pill = pills.first(where: { $0.screenFrame.contains(mouse) }) ?? pills.first else { return dismiss() }
        pill.hold(tab)
        watch()
    }

    // A copy picked in the clipboard tab goes back on the pasteboard, the card closes and, once the app in front
    // has the keyboard again, the copy is pasted into it, with its styling or as plain text.
    private func paste(_ copy: Copy, plain: Bool) {
        clipboard.copy(copy, plain: plain)
        finish()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [clipboard] in clipboard.paste() }
    }

    // Closes the card once something in it was picked, whether a shortcut or the pointer opened it.
    private func finish() {
        guard !pills.contains(where: \.held) else { return dismiss() }
        pills.forEach { $0.setExpanded(false) }
        watch()
        update()
        hover()   // the pointer is under the bar now, off the closed pill
    }

    // Ends what a shortcut opened: Esc, the shortcut again, Return on a result, or a click elsewhere.
    func dismiss() {
        pills.filter(\.held).forEach { $0.release() }
        summoned = false
        watch()
        onSummon?()
        update()
        hover()   // back out of sight, if it was called up over a full-screen app
    }

    // The card opens once the pointer rests on the pill, so one passing over it doesn't open it; it closes after a wait.
    private func hover() {
        let mouse = NSEvent.mouseLocation
        // A drag in progress whose pasteboard holds files. The pill keeps out of its way, so every drag past the menu
        // bar doesn't open it, until the files reach a notch or are shaken; then the shelf opens, ready for the drop.
        let carryingFiles = NSEvent.pressedMouseButtons & 1 != 0 && UserDefaults.standard.bool(forKey: CardPart.shelf.rawValue)
            && NSPasteboard(name: .drag).canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        if carryingFiles {
            let onNotch = NSScreen.screens.contains { !hiddenDisplays.contains($0.uuid) && $0.pillLayout().isOnBar(mouse) }
            if !shook, shake.add(mouse.x, at: ProcessInfo.processInfo.systemUptime) || onNotch {
                shook = true
                if !summoned {
                    summoned = true
                    shookUp = true
                    onSummon?()   // shows the pill if nothing else had it up
                }
            }
        } else {
            shake = Shake()
            shook = false
            if shookUp {
                shookUp = false
                summoned = false
                onSummon?()
            }
        }
        for p in pills where !p.held {   // a card opened by shortcut stays until dismissed
            let called = shook && p.screenFrame.contains(mouse)
            // Over a full-screen app the pill shows once the pointer is pushed to the top, and stays while the
            // pointer keeps to the menu bar's strip or to the pill and its card.
            // A timer that has rung shows it anyway, until the card is opened.
            p.setVisible(!inMissionControl && (!p.inFullScreen || countdown.rang || called || PillLayout.isPushedToTop(mouse, of: p.screenFrame)
                         || (p.visible && (p.expanded || p.strip.contains(mouse) || p.hitRect.contains(mouse)))))
            // Other files pass over the pill to whatever is under it; called ones keep the shelf open until dropped.
            let inside = called || (p.visible && p.hitRect.contains(mouse) && !(carryingFiles && !p.expanded))
            // Clicks pass through to the menu bar, except while the pointer is on the pill (buttons, right-click menu).
            if p.window.ignoresMouseEvents == inside { p.window.ignoresMouseEvents = !inside }
            if inside {
                p.collapseTimer?.invalidate(); p.collapseTimer = nil
                if called, !p.expanded {
                    p.openTimer?.invalidate(); p.openTimer = nil
                    p.setExpanded(true, tab: .shelf)
                    watch()
                } else if !p.expanded, p.openTimer == nil
                            || hypot(mouse.x - p.openFrom.x, mouse.y - p.openFrom.y) > Pill.restDistance {
                    p.openTimer?.invalidate()   // still moving: the wait starts again from here
                    p.openFrom = mouse
                    p.openTimer = .scheduledTimer(withTimeInterval: Pill.openDelay, repeats: false) { [weak self, weak p] _ in
                        p?.openTimer = nil
                        p?.setExpanded(true)
                        self?.watch()
                    }
                }
            } else {
                p.openTimer?.invalidate(); p.openTimer = nil
                if p.expanded, p.collapseTimer == nil, !QuickLook.shared.isOpen {   // the card stays behind Quick Look
                    p.collapseTimer = .scheduledTimer(withTimeInterval: Pill.closeDelay, repeats: false) { [weak self, weak p] _ in
                        p?.collapseTimer = nil
                        p?.setExpanded(false)
                        self?.watch()
                        self?.update()
                        self?.hover()   // a pill shown over a full-screen app leaves with its card
                    }
                }
            }
        }
    }
}

// What the SwiftUI drawing follows; the AppKit side changes it inside the pill's animations.
// The parts of the card that Settings can turn off, by their UserDefaults key.
enum CardPart: String, CaseIterable {
    case headphones = "tileHeadphones", calendar = "tileCalendar", mac = "tileMac", timer = "tileTimer"
    case shelf = "tabShelf", clipboard = "tabClipboard"
}

// What the open card shows.
private enum CardTab: CaseIterable {
    case now, shelf, clipboard

    var symbol: String {
        switch self {
        case .now: "square.grid.2x2.fill"
        case .shelf: "tray.full.fill"
        case .clipboard: "doc.on.clipboard.fill"
        }
    }

    var label: String {
        switch self {
        case .now: "Now"
        case .shelf: "Shelf"
        case .clipboard: "Clipboard"
        }
    }
}

private final class PillState: ObservableObject {
    @Published var track: Track?
    @Published var appIcon: NSImage?   // the player app's icon, shown in place of album art
    @Published var output: Output
    @Published var listening: ListeningMode?
    @Published var expanded: Bool
    @Published var tab = CardTab.now
    @Published var query = ""   // what the shelf or the clipboard is searched for
    @Published var held = false   // opened by a shortcut: stays open, and the keyboard chooses among the results
    @Published var selection = 0  // the result the keyboard is on
    @Published var focus = 0      // bumped to put the cursor in the search field
    @Published var actions = 0    // bumped by ⌘K to show what can be done with the chosen result
    @Published var menu: [[TabAction]]? {   // the Actions list, while it's open
        didSet {
            menuIndex = 0
            menuQuery = ""
            if menu == nil { menuHeight = 0 }
        }
    }
    @Published var menuQuery = ""   // typed while the list is open, to narrow it
    @Published var menuHeight: CGFloat = 0   // the open list's height, which the card grows to hold
    @Published var pressed: PressedKey?   // an action's shortcut, for the tab's footer to run
    @Published var canPaste = true   // the app in front had a place to type when the card opened
    @Published var menuIndex = 0

    init(output: Output, listening: ListeningMode?, expanded: Bool) {
        self.output = output
        self.listening = listening
        self.expanded = expanded
    }
}

private final class Pill {
    static let chips: CGFloat = 26 + 2 * tilesGap   // the status row: its chips, with the gap that's under the hairline over and under them
    static let player: CGFloat = 84    // the Now Playing row under it
    static let tilesGap: CGFloat = 10  // under the hairline, when no player sits there
    static let tiles = Tiles.height + PillView.margin   // the tiles and the room under them
    static let shadow: CGFloat = 40    // room around the open card for its shadow, so the window never cuts it
    static let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
    static let countdownWidth: CGFloat = 32   // "24:59" on the bar's right
    static let reading: CGFloat = 28          // one of the Mac's readings on the bar while nothing is loaded: "CPU" over "52%"
    static let readingPair = 2 * reading + 6  // two of them, at each end of the bar
    static let openDelay: TimeInterval = 0.25
    static let restDistance: CGFloat = 6   // how far the pointer may drift while it rests on the pill
    static let closeDelay: TimeInterval = 0.4

    let window: NSWindow
    let uuid: String
    private let layout: PillLayout
    private let mode: PillMode
    private let countdown: Countdown
    private let clipboard: Clipboard
    private let shelf: Shelf
    private let state: PillState
    private let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    private let onCommand: (MediaCommand) -> Void
    private var reported: Track?   // the player's own word, which an optimistic play/pause gives way to
    var expanded: Bool { state.expanded }
    var held: Bool { state.held }
    var tab: CardTab { state.tab }
    let screenFrame: NSRect
    let displayBounds: CGRect   // the display in Core Graphics' coordinates, where window lists report the menu bar
    var inFullScreen = false    // an app is full screen on this display
    private(set) var visible = true

    // Where the menu bar would be: the top of the screen, as tall as the pill.
    var strip: NSRect {
        NSRect(x: screenFrame.minX, y: screenFrame.maxY - layout.bar.height, width: screenFrame.width, height: layout.bar.height)
    }
    var openTimer: Timer?
    var openFrom: NSPoint = .zero   // where the pointer was when the open wait began
    var collapseTimer: Timer?
    private var keyed: NSObjectProtocol?

    // The card under the bar: the chips, a hairline, the player if there is a track, then the tiles.
    static let tools: CGFloat = 26 + tilesGap  // the search field and the remove button over a tab's content, and the gap under them
    static let footer: CGFloat = tilesGap + 26 + tilesGap  // the blurred bar along the bottom of the shelf and the clipboard
    static let underRows = tilesGap + footer   // under the last row: the same gap as between the other rows, then the footer
    static let emptySlot: CGFloat = 84   // the box saying what an empty shelf or clipboard is for, or that files can be dropped
    static let emptyTab = tilesGap + tools + emptySlot + underRows   // an empty shelf or clipboard: its tools and that box
    static let fullTab = tilesGap + tools + PillLayout.clipList + underRows   // its tools, then the list beside the preview
    static let previewWidth: CGFloat = 200

    // Under the chips and the hairline, each tab takes the room its content needs; while the Actions list is
    // open, the card is at least tall enough to hold it above the footer's button, a gap's width under the bar.
    static func card(_ track: Track?, _ tab: CardTab, files: Int, copies: Int, menu: CGFloat) -> CGFloat {
        let content: CGFloat = switch tab {
        case .now: chips + 1 + (track == nil ? tilesGap : player) + tiles
        case .shelf: chips + 1 + (files == 0 ? emptyTab : fullTab)
        case .clipboard: chips + 1 + (copies == 0 ? emptyTab : fullTab)
        }
        return menu > 0 ? max(content, tilesGap + menu + menuGap) : content
    }

    static let menuGap = footer / 2 + 13 + 6   // from the card's bottom to the Actions list: the button, then a little air

    // What the bar says on a display without a cutout.
    static func barText(_ mode: PillMode, _ track: Track?) -> String? { track?.text ?? (mode == .anc ? mode.label : nil) }

    // Core Text measures fallback fonts too; NSAttributedString.size() doesn't.
    static func textWidth(_ text: String) -> CGFloat {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return ceil(CTLineGetTypographicBounds(line, nil, nil, nil)) + 2
    }

    // A running countdown takes the right end; otherwise a track brings its bars or pause mark, a rung timer its bell.
    // With nothing loaded the Mac's readings take the icon's place and, unless something else has it, the right end;
    // beside a cutout the pill reaches out far enough to hold them, clear of the cutout.
    static func barWidth(_ layout: PillLayout, _ mode: PillMode, _ track: Track?, counting: Bool, rang: Bool) -> CGFloat {
        let readings = mode == .media && track == nil
        guard !layout.hasCutout else {
            return layout.bar.width + (readings ? 2 * max(0, PillLayout.edge + readingPair + PillLayout.gap - PillLayout.wing) : 0)
        }
        let trailing: CGFloat? = counting ? countdownWidth : track != nil || rang ? PillLayout.icon : readings ? readingPair : nil
        return PillLayout.barWidth(text: barText(mode, track).map(textWidth), trailing: trailing) + (readings ? readingPair - PillLayout.icon : 0)
    }

    // The window reaches below the bar and beyond its sides for the card;
    // the pill is centred in it and fills only what's shown.
    var hitRect: NSRect {
        let w = state.expanded ? layout.open.width : Self.barWidth(layout, mode, state.track, counting: countdown.session != nil, rang: countdown.rang)
        let h = layout.bar.height + (state.expanded ? Self.card(state.track, state.tab, files: shelf.files.count, copies: clipboard.all.count, menu: state.menuHeight) : 0)
        let f = window.frame
        return NSRect(x: f.midX - w / 2, y: f.maxY - h, width: w, height: h)
            .insetBy(dx: 0, dy: -2)   // the pointer can sit on the screen's top edge
    }

    init(screen: NSScreen, mode: PillMode, color: NSColor, track: Track?, output: Output, listening: ListeningMode?, expanded: Bool,
         menu: NSMenu?,
         tap: AudioTap, glance: Glance, countdown: Countdown, shelf: Shelf, clipboard: Clipboard, onCommand: @escaping (MediaCommand) -> Void, onOpen: @escaping () -> Void,
         onDismiss: @escaping () -> Void, onPaste: @escaping (Copy, Bool) -> Void) {
        screenFrame = screen.frame
        displayBounds = CGDisplayBounds(screen.displayID)
        layout = screen.pillLayout()
        self.mode = mode
        self.countdown = countdown
        self.clipboard = clipboard
        self.shelf = shelf
        uuid = screen.uuid
        state = PillState(output: output, listening: listening, expanded: expanded)
        self.onCommand = onCommand
        // Room for the tallest card: the player over the tiles, or a full clipboard list.
        let below = Self.chips + 1 + max(Self.player + Self.tiles, Self.fullTab) + Self.shadow
        var frame = layout.open.insetBy(dx: -Self.shadow, dy: 0)
        frame.origin.y -= below
        frame.size.height += below

        // A non-activating panel: clicking the pill never takes focus from the app in front.
        let panel = PillPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.place = frame
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true   // only the search field takes the keyboard; buttons never do
        window = panel
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar
        // Without .fullScreenAuxiliary macOS keeps the window out of full-screen spaces; there the pill is hidden
        // by its own rule instead, so the pointer at the top can bring it back.
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let root = NSView(frame: NSRect(origin: .zero, size: frame.size))
        root.menu = menu
        window.contentView = root

        let view = PillView(layout: layout, mode: mode, color: color,
                            reduceMotion: reduceMotion, state: state, tap: tap, glance: glance, countdown: countdown, shelf: shelf, clipboard: clipboard,
                            onCommand: { [weak self] in self?.send($0) },
                            onOpen: onOpen, onDismiss: onDismiss, onPaste: onPaste)
        // Back from Quick Look, a card opened by shortcut puts the cursor in its search field again.
        keyed = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: panel,
                                                       queue: .main) { [weak self] _ in
            if self?.state.held == true { self?.state.focus += 1 }
        }
        let host = FirstClickHostingView(rootView: view)
        host.frame = root.bounds
        root.addSubview(host)
        setTrack(track)
    }

    func setTrack(_ track: Track?) {
        reported = track
        if track?.bundle != state.track?.bundle {
            state.appIcon = track?.bundle.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        withAnimation(reduceMotion ? nil : PillView.open) { state.track = track }
    }

    func setOutput(_ output: Output) { state.output = output }

    func setListening(_ mode: ListeningMode?) { state.listening = mode }

    func setVisible(_ on: Bool) {
        guard on != visible else { return }
        visible = on
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            window.animator().alphaValue = on ? 1 : 0
        }
    }

    // Opened by a shortcut: on that tab, taking the keyboard, with the cursor in the search field.
    func hold(_ tab: CardTab) {
        setVisible(true)
        openTimer?.invalidate(); openTimer = nil
        collapseTimer?.invalidate(); collapseTimer = nil
        state.held = true
        state.selection = 0
        state.canPaste = Clipboard.focusTakesText()   // before the panel takes the keyboard
        if state.expanded {
            state.query = ""
            state.menu = nil
            withAnimation(reduceMotion ? nil : PillView.open) { state.tab = tab }
        } else {
            setExpanded(true, tab: tab)
        }
        window.ignoresMouseEvents = false
        window.makeKey()
        // After the window has settled as key, or it hands the cursor to its first control instead.
        DispatchQueue.main.async { [state] in if state.held { state.focus += 1 } }
    }

    // ⌘K opens or closes the Actions list, and an action's shortcut runs it, open or not. While the list is open
    // every key is its: typing narrows it, Delete takes a letter back, ↑ and ↓ choose, Return runs, Esc closes.
    func handleActionKey(_ e: NSEvent) -> Bool {
        if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "k" {
            if state.menu != nil { state.menu = nil } else { state.actions += 1 }
            return true
        }
        let key = ActionKey(e)
        // Space previews, unless it's being typed into the search field.
        if key == .space, state.tab != .now, state.query.isEmpty, state.menu == nil {
            state.pressed = PressedKey(key: key)
            return true
        }
        if state.tab != .now, ActionKey.taken.contains(key) {
            state.pressed = PressedKey(key: key)
            return true
        }
        guard let menu = state.menu else { return false }
        let actions = ActionList.shown(menu, query: state.menuQuery).flatMap { $0 }
        switch e.keyCode {
        case 125, 126:   // ↓, ↑
            state.menuIndex = min(max(state.menuIndex + (e.keyCode == 125 ? 1 : -1), 0), max(actions.count - 1, 0))
        case 36, 76:     // Return, Enter
            guard state.menuIndex < actions.count else { break }
            let action = actions[state.menuIndex]   // closing the list resets its index
            state.menu = nil
            action.run()
        case 53:         // Esc
            state.menu = nil
        case 51:         // Delete
            state.menuQuery = String(state.menuQuery.dropLast())
            state.menuIndex = 0
        default:
            // Printable text only: no ⌘ or ⌃ shortcuts, no control characters, no function keys (Apple puts those
            // at U+F700–U+F8FF).
            guard e.modifierFlags.intersection([.command, .control]).isEmpty, let typed = e.characters, !typed.isEmpty,
                  typed.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value) })
            else { break }
            state.menuQuery += typed
            state.menuIndex = 0
        }
        return true
    }

    func release() {
        state.held = false
        state.focus = 0
        window.ignoresMouseEvents = true
        setExpanded(false)
    }

    // Every opening starts on the tab asked for; closing keeps the tab, so the card doesn't change as it leaves.
    func setExpanded(_ on: Bool, tab: CardTab = .now) {
        guard on != state.expanded else { return }
        state.menu = nil
        if on {
            if !state.held { state.canPaste = Clipboard.focusTakesText() }
            state.tab = tab
            state.query = ""
        }
        withAnimation(reduceMotion ? nil : on ? PillView.open : PillView.close) { state.expanded = on }
        // Typing in the search field made the panel key; putting it back in line returns the keyboard to the app in front.
        if !on, window.isKeyWindow {
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
    }

    // Play/pause answers on the press; the player reports within a second, and if it never does, the pill goes back.
    private func send(_ command: MediaCommand) {
        onCommand(command)
        guard command == .togglePlayPause, let track = state.track else { return }
        state.track = track.toggled(at: .now)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.state.track != self.reported else { return }
            self.state.track = self.reported
        }
    }

    func close() {
        openTimer?.invalidate()
        collapseTimer?.invalidate()
        keyed.map(NotificationCenter.default.removeObserver)
        window.orderOut(nil)
    }
}

// A borderless panel refuses the keyboard unless told otherwise; the search field needs it. Its place never changes
// once set, so a window manager that moves the key window (a shortcut to centre it) leaves the pill where it is.
private final class PillPanel: NSPanel {
    var place: NSRect?

    override var canBecomeKey: Bool { true }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(place ?? frameRect, display: flag)
    }

    override func setFrameOrigin(_ point: NSPoint) {
        super.setFrameOrigin(place?.origin ?? point)
    }
}

// Quick Look for the shelf and the clipboard: the system's own preview window. macOS won't bring an app that lives
// in the menu bar forward on its own, so the window shows without the keyboard: the card keeps it and passes
// Quick Look its keys. With no window of the app in front, Quick Look finds no controller up the responder chain,
// so this hands it its items, and hears it close from the window's own notice (its delegate isn't always told).
final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var count = 0
    private var item: (Int) -> URL? = { _ in nil }
    private var onMove: (Int) -> Void = { _ in }
    private var card: NSWindow?          // the card that had the keyboard when it opened, which gets it back
    private var front: NSRunningApplication?   // the app in front when it opened, which a click in Quick Look displaces
    private var arrival: NSObjectProtocol?     // waits for that app to be in front again
    private var closing: NSObjectProtocol?

    var isOpen: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible }

    // `item` makes a result's file only when Quick Look gets to it; `onMove` follows the stepping in the card's list.
    func show(count: Int, at index: Int, item: @escaping (Int) -> URL?, onMove: @escaping (Int) -> Void) {
        guard count > 0, let panel = QLPreviewPanel.shared() else { return }
        Clipboard.clearPreviews()   // anything a close by mouse left behind
        self.count = count
        self.item = item
        self.onMove = onMove
        card = NSApp.windows.first { $0 is PillPanel && $0.isKeyWindow }
        front = NSWorkspace.shared.frontmostApplication
        closing = closing ?? NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel,
                                                                    queue: .main) { [weak self] _ in self?.closed() }
        panel.dataSource = self
        // On the card's screen; moved there only from another one, so a place the user chose is kept.
        if let screen = NSScreen.underPointer, panel.screen != screen { screen.centre(panel) }
        panel.orderFrontRegardless()   // on screen first, or it opens on "No items selected"
        panel.reloadData()
        panel.currentPreviewItemIndex = index
    }

    func close() { QLPreviewPanel.shared()?.close() }

    // ↑ ↓ ← → from the card's keyboard; the card's choice follows.
    func step(_ by: Int) {
        guard let panel = QLPreviewPanel.shared() else { return }
        let next = min(max(panel.currentPreviewItemIndex + by, 0), count - 1)
        panel.currentPreviewItemIndex = next
        onMove(next)
    }

    // Closed by a key or its own button: its files go, the app before comes back if a click in Quick Look brought
    // this one forward, and the card that had the keyboard takes it again.
    private func closed() {
        Clipboard.clearPreviews()
        let card = self.card, front = self.front
        self.card = nil
        self.front = nil
        guard NSApp.isActive, let front, front != .current else {
            card?.makeKey()
            return
        }
        // Taken while the other app is still arriving, the keyboard would go with it; so the card takes it after.
        // ponytail: a fixed 0.2 s after the app is reported active, since its windows' own switch sends no notice;
        // lengthen it if a slow app still takes the keyboard back.
        arrival = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                    object: nil, queue: .main) { [weak self] _ in
            self?.arrival.map(NSWorkspace.shared.notificationCenter.removeObserver)
            self?.arrival = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { card?.makeKey() }
        }
        NSApp.yieldActivation(to: front)
        front.activate()
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { count }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        (item(index) ?? URL(fileURLWithPath: "/dev/null")) as NSURL
    }
}

// The panel is rarely key, so without this the first click would only be spent on focus.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// Black pill flush with the top of the screen, bottom corners rounded, washed in the state's colour towards its
// lower edge (the top stays black, to meet the cutout). Its icons are one set that travels between
// the collapsed bar and the open card, so both read as one object changing shape.
// Springs with no bounce, so hovering out halfway turns the pill around
// from where it is, and closing is quicker than opening. The icons move on the shape's clock; the text fades in
// a beat later, once the icons have crossed it, and out at once.
private struct PillView: View {
    static let open = Animation.spring(duration: 0.34, bounce: 0)
    static let close = Animation.spring(duration: 0.26, bounce: 0)
    static let reveal = open.delay(0.1)
    static let conceal = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.15)
    static let swap = Animation.spring(duration: 0.35, bounce: 0)     // play and pause trading places
    static let press = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.15)
    static let margin: CGFloat = 20   // the card's padding at its sides and under its last row

    let layout: PillLayout
    let mode: PillMode
    let color: NSColor
    let reduceMotion: Bool
    @ObservedObject var state: PillState
    let tap: AudioTap
    let glance: Glance
    @ObservedObject var countdown: Countdown
    @ObservedObject var shelf: Shelf          // its count sets the shelf tab's height
    @ObservedObject var clipboard: Clipboard   // its count sets the clipboard tab's height
    let onCommand: (MediaCommand) -> Void
    let onOpen: () -> Void
    let onDismiss: () -> Void
    let onPaste: (Copy, Bool) -> Void   // the copy, and whether as plain text
    @State private var dropping = false   // files are being held over the pill
    @AppStorage(CardPart.headphones.rawValue) private var showsBattery = true
    @AppStorage(CardPart.shelf.rawValue) private var showsShelf = true
    @AppStorage(CardPart.clipboard.rawValue) private var showsClipboard = true
    @Namespace private var space
    @State private var opening = false   // the press on the icon and title, which the travelling icon follows too

    private var open: Bool { state.expanded }
    private var playing: Bool { state.track?.playing == true }
    private var idle: Bool { mode == .media && !playing }
    private var readings: Bool { mode == .media && state.track == nil }   // nothing loaded: the bar shows how busy the Mac is
    private var tint: Color { Color(nsColor: color) }
    // A grey, Monochrome among them, washes nothing: the pill stays black with a plain edge.
    private var grey: Bool { color.usingColorSpace(.sRGB)?.saturationComponent == 0 }
    private var wash: Color { grey ? .clear : tint }
    // The card's ground on macOS 26 and later, like the system's own panels: nearly opaque, so its pieces stand out
    // whatever is behind it, with a hint of the glass under it. It stays dark in light mode, as the pill it grows from
    // does, and takes the state's colour as the pill's wash and edge.
    static let panel = Color(red: 0.15, green: 0.16, blue: 0.157).opacity(0.92)

    // Black over the notch's height, then an eased fade into the glass, so no band shows under the chips.
    static func notchFade(bar: CGFloat, total: CGFloat) -> [Gradient.Stop] {
        let fade: [(below: CGFloat, alpha: Double)] = [(0, 1), (10, 0.75), (22, 0.4), (36, 0.12), (48, 0)]
        return [.init(color: .black, location: 0)]
            + fade.map { .init(color: .black.opacity($0.alpha), location: min(1, (bar + $0.below) / total)) }
    }
    private var edge: Color { grey ? .white.opacity(0.5) : tint }

    var body: some View {
        let h = layout.bar.height
        let card = Pill.card(state.track, state.tab, files: shelf.files.count, copies: clipboard.all.count, menu: state.menuHeight)
        let width = open ? layout.open.width : Pill.barWidth(layout, mode, state.track, counting: countdown.session != nil, rang: countdown.rang)
        let radius: CGFloat = open ? 24 : min(13, h / 2 - 1)   // a 24pt menu bar can't take 13pt corners
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
        ZStack(alignment: .top) {
            // The card keeps its final size and the growing pill uncovers it, so nothing reflows mid-motion.
            // On macOS 26 and later the open card is the system's Liquid Glass under a nearly opaque ground, black where
            // it meets the notch; the collapsed pill stays black with its wash and edge.
            ZStack {
                if #available(macOS 26, *) {
                    shape.fill(Self.panel)
                        .glassEffect(.regular, in: shape)
                        .overlay { LinearGradient(stops: Self.notchFade(bar: h, total: h + card), startPoint: .top, endPoint: .bottom) }
                        .environment(\.colorScheme, .dark)
                    shape.fill(.black).opacity(open ? 0 : 1)
                } else {
                    shape.fill(.black)
                }
            }
                .frame(width: width, height: h + (open ? card : 0))
                .overlay { LinearGradient(colors: [.clear, wash.opacity(idle ? 0.16 : 0.32)], startPoint: .top, endPoint: .bottom) }
                .overlay(alignment: .bottom) {
                    // The countdown has the visualizer's place, so the sound shows as a glow along the lower edge.
                    if playing, countdown.session != nil, !open, !reduceMotion {
                        Glow(tap: tap, tint: tint, bar: h).frame(width: width)
                    }
                }
                .overlay(alignment: .top) {
                    self.card
                        .environment(\.colorScheme, .dark)   // the pill is always dark, whatever the system wears
                        .frame(width: layout.open.width, height: card)
                        .padding(.top, h)
                        .opacity(open ? 1 : 0)
                        .blur(radius: open ? 0 : 2)
                        .animation(reduceMotion ? nil : open ? Self.reveal : Self.conceal, value: open)
                        .allowsHitTesting(open)
                }
                // The edge fades in with the wash, so no line shows along the top of the screen.
                .overlay {
                    shape.stroke(LinearGradient(colors: [.clear, edge.opacity(idle ? 0.14 : 0.28)], startPoint: .top, endPoint: .bottom),
                                 lineWidth: 1)
                }
                .overlay {
                    // A timer that has rung: the colour breathes for a minute, then holds, until the card is opened;
                    // with Reduce Motion on it holds from the start.
                    if countdown.rang, !open {
                        if reduceMotion || !countdown.ringing {
                            shape.fill(tint.opacity(0.3))
                        } else {
                            TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                                shape.fill(tint.opacity(0.2 + 0.2 * sin(context.date.timeIntervalSinceReferenceDate * 5)))
                            }
                        }
                    }
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(open ? 0.3 : 0), radius: 14, y: 6)
            bar(width: width, height: h)
            icons
            // Outside the card's clip, so on a short card it can reach up over the chips. Its bottom sits just above
            // the footer's Actions button, at the card's right margin.
            if open, let menu = state.menu {
                ActionList(groups: menu, query: state.menuQuery, index: $state.menuIndex, tint: tint) { action in
                    state.menu = nil
                    action.run()
                }
                .environment(\.colorScheme, .dark)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    withAnimation(reduceMotion ? nil : Self.open) { state.menuHeight = height }
                }
                .frame(width: layout.open.width - 2 * Self.margin, height: h + card - Pill.menuGap, alignment: .bottomTrailing)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)))
            }
        }
        .animation(reduceMotion ? nil : Self.press, value: state.menu == nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .focusEffectDisabled()   // the card has its own keyboard (search, arrows, ⌘K); a system ring left on a button only confuses
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            guard showsShelf else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { shelf.add([url]) } }
                }
            }
            return true
        }
    }

    // Each icon follows the spot marked for it: in the bar, or in the card once it's open.
    // Collapsed, the app's icon stands for a track and the state's icon shows only for Noise Cancellation;
    // open, the state's icon sits in its chip while Noise Cancellation is on.
    private var icons: some View {
        let stateOpacity: Double = open ? (mode == .anc ? 1 : 0) : state.track != nil || idle ? 0 : 1
        return ZStack {
            // Kept on the other tabs, hidden on the bar's spot: without a spot to follow it would take the whole window.
            if state.track != nil {
                art
                    .aspectRatio(1, contentMode: .fit)
                    .matchedGeometryEffect(id: Spot.art, in: space, isSource: false)
                    .scaleEffect(opening ? 0.95 : 1)
                    .animation(reduceMotion ? nil : Self.press, value: opening)
                    .opacity(open && state.tab != .now ? 0 : 1)
            }
            Image(systemName: mode.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityLabel(mode.label)
                .frame(width: PillLayout.icon, height: 18)
                .opacity(stateOpacity)
                .matchedGeometryEffect(id: Spot.state, in: space, isSource: false)
        }
        .allowsHitTesting(false)
    }

    // The player app's icon; a note on a tile for a player that has none. App icons are drawn with a margin
    // around their shape (824 of 1024 points on Apple's icon grid); scaled up, the shape itself fills the frame,
    // so its edge lines up with the chips and tiles.
    @ViewBuilder private var art: some View {
        if let icon = state.appIcon {
            Image(nsImage: icon).resizable().scaleEffect(1024 / 824)
        } else {
            GeometryReader { g in
                RoundedRectangle(cornerRadius: g.size.height * 0.23, style: .continuous)
                    .fill(.white.opacity(0.12))
                    .overlay {
                        Image(systemName: "music.note")
                            .font(.system(size: g.size.height * 0.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                    }
            }
        }
    }

    private enum Spot { case art, state }

    // The collapsed bar: the icon on the left, what's playing on the right. Without a cutout the text sits between.
    private func bar(width: CGFloat, height: CGFloat) -> some View {
        Color.clear
            .frame(width: width, height: height)
            .overlay(alignment: .leading) {
                HStack(spacing: PillLayout.gap) {
                    ZStack {
                        // Each icon stays on its bar spot while the card has no place for it.
                        Color.clear.frame(width: PillLayout.icon, height: 18)
                            .matchedGeometryEffect(id: Spot.state, in: space, isSource: !open || !showsListening)
                        Color.clear.frame(width: PillLayout.icon, height: 18)
                            .matchedGeometryEffect(id: Spot.art, in: space, isSource: !open || state.tab != .now)
                        if readings { MacReadings(glance: glance, tint: tint, left: true).opacity(open ? 0 : 1) }
                    }
                    if !layout.hasCutout, let text = Pill.barText(mode, state.track) {
                        Marquee(text: NSAttributedString(string: text, attributes: [.font: Pill.font, .foregroundColor: color]),
                                color: color, reduceMotion: reduceMotion)
                            .frame(width: min(Pill.textWidth(text), PillLayout.maxText), height: height)
                            .opacity(open ? 0 : 1)
                    }
                }
                .padding(.leading, PillLayout.edge)
                .fixedSize()
            }
            .overlay(alignment: .trailing) {
                // The mark stays at the top-right corner and rides the edge out.
                trailing
                    .frame(minWidth: PillLayout.icon, minHeight: 18)
                    .padding(.trailing, PillLayout.edge)
            }
            .clipped()
            .allowsHitTesting(false)
    }

    // The bell once a timer has rung, until the card is opened; the countdown while one runs, playing or not;
    // else bars while something plays, a pause mark while a track waits, or with nothing loaded the Mac's readings.
    @ViewBuilder private var trailing: some View {
        if countdown.rang {
            // The bell rings in short bursts, hanging from its top.
            let still = reduceMotion || !countdown.ringing
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Image(systemName: "bell.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .rotationEffect(.degrees(still || t.truncatingRemainder(dividingBy: 1.5) > 0.6 ? 0 : 18 * sin(t * 20)), anchor: .top)
            }
            .accessibilityLabel("Time's up")
        } else if let session = countdown.session {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Countdown.text(remaining: session.end.timeIntervalSince(context.date)))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(tint)
                    .frame(width: Pill.countdownWidth, alignment: .trailing)
            }
            .accessibilityLabel(session.focus ? "Focus session" : "Timer")
        } else if playing {
            Group {
                if reduceMotion {
                    Image(systemName: "waveform").font(.system(size: 13, weight: .semibold))
                } else {
                    Visualizer(tap: tap)
                }
            }
            .foregroundStyle(tint)
            .accessibilityLabel("Media playing")
        } else if state.track != nil {
            Image(systemName: "pause.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
                .accessibilityLabel("Paused")
        } else if readings {
            MacReadings(glance: glance, tint: tint, left: false).opacity(open ? 0 : 1)
        }
    }

    // Status chips, a hairline, the player if there is a track, then the tiles.
    private var card: some View {
        // The shelf or the clipboard under the chips and the hairline, grown with the card while the Actions list is open.
        let tabHeight = Pill.card(state.track, state.tab, files: shelf.files.count, copies: clipboard.all.count,
                                  menu: state.menuHeight) - Pill.chips - 1
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                if showsListening {
                    Button {
                        AirPodsMonitor.showMenu(current: state.listening ?? (mode == .anc ? .noiseCancellation : nil))
                    } label: {
                        chip(listeningText, on: mode == .anc) {
                            ZStack {
                                Color.clear.frame(width: PillLayout.icon, height: 18)
                                    .matchedGeometryEffect(id: Spot.state, in: space, isSource: open)
                                if mode != .anc { chipIcon(PillMode.anc.icon).opacity(0.55) }
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(Press(reduceMotion: reduceMotion))
                    .focusable(false)
                }
                if !state.output.name.isEmpty {
                    chip(state.output.volume.map { "\(state.output.name) · \($0)%" } ?? state.output.name, on: false) {
                        chipIcon(state.output.headphones ? "headphones" : "speaker.wave.2.fill")
                    } trailing: {
                        if showsBattery, state.output.headphones { HeadphonesBattery(glance: glance) }
                    }
                }
                Spacer(minLength: 0)
                tabs
            }
            .frame(height: Pill.chips)
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
            switch state.tab {
            case .now:
                if let track = state.track {
                    player(track).frame(height: Pill.player)
                } else {
                    Color.clear.frame(height: Pill.tilesGap)
                }
                Tiles(glance: glance, countdown: countdown, tint: tint, reduceMotion: reduceMotion)
                    .frame(height: Pill.tiles, alignment: .top)
            case .shelf:
                ShelfView(shelf: shelf, query: $state.query, selection: $state.selection, held: state.held, focus: state.focus,
                          actions: state.actions, menu: $state.menu, pressed: state.pressed, dropping: dropping, tint: tint, reduceMotion: reduceMotion, onDismiss: onDismiss)
                    .frame(height: tabHeight)
            case .clipboard:
                ClipboardView(clipboard: clipboard, query: $state.query, selection: $state.selection, held: state.held,
                              focus: state.focus, actions: state.actions, menu: $state.menu, pressed: state.pressed,
                              canPaste: state.canPaste, tint: tint, reduceMotion: reduceMotion,
                              onPaste: onPaste, onDismiss: onDismiss)
                    .frame(height: tabHeight)
            }
        }
        .padding(.horizontal, Self.margin)
    }

    // No tab bar when both extra tabs are turned off.
    @ViewBuilder private var tabs: some View {
        let shown = CardTab.allCases.filter { $0 == .now || ($0 == .shelf ? showsShelf : showsClipboard) }
        if shown.count > 1 {
            tabBar(shown)
        }
    }

    private func tabBar(_ shown: [CardTab]) -> some View {
        HStack(spacing: 2) {
            ForEach(shown, id: \.self) { tab in
                Button {
                    state.query = ""
                    state.menu = nil
                    withAnimation(reduceMotion ? nil : Self.open) { state.tab = tab }
                } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.tab == tab ? tint : Color.primary.opacity(0.4))
                        .frame(width: 32, height: 26)
                        .background(state.tab == tab ? tint.opacity(0.2) : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(Press(reduceMotion: reduceMotion))
                .focusable(false)   // the keyboard belongs to the search field, not to a tab
                .accessibilityLabel(tab.label)
            }
        }
    }

    // Noise Cancellation means nothing without headphones.
    private var showsListening: Bool { mode == .anc || state.output.headphones }

    // The headphones' own mode when it is known and isn't Noise Cancellation; otherwise just on or off.
    private var listeningText: String {
        if mode == .anc { return "\(PillMode.anc.label) on" }
        if let label = state.listening?.label, state.listening != .off { return label }
        return "\(PillMode.anc.label) off"
    }

    private func chip(_ text: String, on: Bool, @ViewBuilder icon: () -> some View) -> some View {
        chip(text, on: on, icon: icon) { EmptyView() }
    }

    private func chip(_ text: String, on: Bool, @ViewBuilder icon: () -> some View, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 2) {
            icon()
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.primary.opacity(on ? 0.95 : 0.8))
                .lineLimit(1)
            trailing()
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .frame(height: 26)
        .background(on ? tint.opacity(0.2) : Color.primary.opacity(0.07), in: Capsule())
    }

    private func chipIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.primary.opacity(0.7))
            .frame(width: PillLayout.icon, height: 18)
    }

    // One row: icon; title, artist and progress; previous, play/pause, next.
    private func player(_ track: Track) -> some View {
        HStack(spacing: 14) {
            Button(action: onOpen) {
                HStack(spacing: 14) {
                    Color.clear
                        .frame(width: 52, height: 52)
                        .matchedGeometryEffect(id: Spot.art, in: space, isSource: open)
                    VStack(alignment: .leading, spacing: 2) {
                        Title(text: track.title, reduceMotion: reduceMotion)
                        if !track.artist.isEmpty {   // a browser tab often names no artist; no empty line then
                            Text(track.artist)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.7))
                                .lineLimit(1)
                        }
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            progress(track, at: context.date)
                        }
                        .id(track.title)   // a new track starts its bar afresh instead of sliding back
                        .frame(height: 10)
                        .padding(.top, 8)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Press(reduceMotion: reduceMotion, held: $opening))
            .accessibilityLabel("Show \(track.title)")
            HStack(spacing: 2) {
                control("Previous", .previousTrack, alignment: .leading) { glyph("backward.fill", size: 14) }
                control(track.playing ? "Pause" : "Play", .togglePlayPause) {
                    ZStack {
                        swapping(glyph("pause.fill", size: 20), shown: track.playing)
                        swapping(glyph("play.fill", size: 20), shown: !track.playing)
                    }
                    .animation(reduceMotion ? nil : Self.swap, value: track.playing)
                }
                control("Next", .nextTrack, alignment: .trailing) { glyph("forward.fill", size: 14) }   // flush with the tiles' edge
            }
        }
    }

    @ViewBuilder private func progress(_ track: Track, at now: Date) -> some View {
        if let duration = track.duration, duration > 0, let position = track.position(at: now) {
            let p = min(max(position, 0), duration)
            HStack(spacing: 8) {
                Text(Self.time(p))
                Capsule().fill(Color.primary.opacity(0.1))
                    .overlay(alignment: .leading) {
                        GeometryReader { g in Capsule().fill(Color.primary).frame(width: g.size.width * p / duration) }
                    }
                    .frame(height: 3)
                    .animation(reduceMotion || !track.playing ? nil : .linear(duration: 1), value: p)   // glides between ticks
                Text("-" + Self.time(duration - p))
            }
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(Color.primary.opacity(0.65))
        }
    }

    private static func time(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    private func glyph(_ symbol: String, size: CGFloat) -> some View {
        Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(Color.primary)
    }

    // One icon becoming the other: the leaving one shrinks far and blurs as the new one grows in its place.
    private func swapping(_ icon: some View, shown: Bool) -> some View {
        icon.opacity(shown ? 1 : 0).scaleEffect(shown ? 1 : 0.3).blur(radius: shown ? 0 : 2)
    }

    // 40pt targets, the size a mouse needs, around small glyphs.
    private func control(_ name: String, _ command: MediaCommand, alignment: Alignment = .center,
                         @ViewBuilder label: () -> some View) -> some View {
        Button { onCommand(command) } label: {
            label().frame(width: 40, height: 40, alignment: alignment).contentShape(Rectangle())
        }
        .buttonStyle(Press(reduceMotion: reduceMotion))
        .accessibilityLabel(name)
    }
}

// How busy the Mac is, on the bar while nothing is loaded: processor and graphics at the left end, memory and disk
// at the right, each a short label over its percentage. Only this view redraws with the readings.
private struct MacReadings: View {
    @ObservedObject var glance: Glance
    let tint: Color
    let left: Bool

    var body: some View {
        HStack(spacing: Pill.readingPair - 2 * Pill.reading) {
            if left {
                reading("CPU", "Processor", glance.mac.processor)
                if let graphics = glance.mac.graphics { reading("GPU", "Graphics", graphics) }
            } else {
                if let memory = glance.mac.memory { reading("MEM", "Memory", memory) }
                if let disk = glance.mac.disk { reading("SSD", "Disk", disk) }
            }
        }
    }

    private func reading(_ short: String, _ name: String, _ percent: Int) -> some View {
        VStack(spacing: 0) {
            Text(short).font(.system(size: 7.5, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            Text("\(percent)%").font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(tint)
        }
        .frame(width: Pill.reading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(percent) percent")
    }
}

// The headphones' battery, at the end of the output chip while sound goes to them. Only this view redraws with it.
private struct HeadphonesBattery: View {
    @ObservedObject var glance: Glance

    var body: some View {
        if let headphones = glance.headphones, let level = headphones.level {
            HStack(spacing: 3) {
                Text("·")
                Image(systemName: Self.symbol(level))
                Text("\(level)%")
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(Color.primary.opacity(0.8))
            .padding(.leading, 2)
            .help(headphones.charger.map { "\(headphones.name), case \($0)%" } ?? headphones.name)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Headphones battery \(level) percent")
        }
    }

    // The battery glyph nearest the level, in quarters.
    static func symbol(_ level: Int) -> String {
        "battery.\(min(max((level + 12) / 25 * 25, 0), 100))percent"
    }
}

// A dashed box that says what an empty tab is for; it lights up while files are held over the pill.
private struct EmptySlot: View {
    let symbol: String
    let title: String
    let detail: String
    var lit = false
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(lit ? tint : Color.primary.opacity(0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.85))
                Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.primary.opacity(0.65))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background((lit ? tint.opacity(0.12) : Color.primary.opacity(0.03)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(lit ? tint : Color.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .accessibilityElement(children: .combine)
    }
}

// Over a tab's content: a search field, and one button that empties the tab. The button is always there,
// dimmed while there is nothing to remove.
private struct TabTools: View {
    let prompt: String
    @Binding var query: String
    @Binding var selection: Int   // which result the arrow keys are on
    let results: Int
    let focus: Int                // above zero, the field takes the cursor
    let remove: String
    let nothingToSearch: Bool
    let nothingToRemove: Bool
    let reduceMotion: Bool
    let submit: () -> Void        // Return on the chosen result
    let action: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.5))
                TextField(prompt, text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .focused($focused)
                    .onSubmit(submit)
                    .onKeyPress(.downArrow) { move(1) }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onChange(of: query) { selection = 0 }
                    .onChange(of: focus, initial: true) { if focus > 0 { DispatchQueue.main.async { focused = true } } }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(Color.primary.opacity(0.5))
                    }
                    .buttonStyle(Press(reduceMotion: reduceMotion))
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .disabled(nothingToSearch)
            Button {
                withAnimation(reduceMotion ? nil : PillView.open, action)
            } label: {
                Text(remove)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Color.primary.opacity(0.1), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(Press(reduceMotion: reduceMotion))
            .disabled(nothingToRemove)
            .opacity(nothingToRemove ? 0.4 : 1)
        }
    }

    private func move(_ step: Int) -> KeyPress.Result {
        selection = min(max(selection + step, 0), max(results - 1, 0))
        return .handled
    }
}

// One action in the Actions list.
private struct TabAction: Identifiable {
    let id = UUID()
    let title: String
    let symbol: String
    let key: ActionKey?
    let destructive: Bool
    let run: () -> Void

    init(_ title: String, _ symbol: String, key: ActionKey? = nil, destructive: Bool = false, run: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.key = key
        self.destructive = destructive
        self.run = run
    }
}

// An action's keyboard shortcut, shown beside it in the Actions list. They work with the list open or not.
private struct ActionKey: Equatable {
    let key: String   // "↵", or a lowercase letter
    let modifiers: NSEvent.ModifierFlags

    static let enter = ActionKey(key: "↵", modifiers: [])
    static let space = ActionKey(key: "␣", modifiers: [])
    static let optionEnter = ActionKey(key: "↵", modifiers: .option)
    static let commandEnter = ActionKey(key: "↵", modifiers: .command)
    static let commandO = ActionKey(key: "o", modifiers: .command)
    static let shiftCommandP = ActionKey(key: "p", modifiers: [.shift, .command])
    static let controlX = ActionKey(key: "x", modifiers: .control)
    static let controlShiftX = ActionKey(key: "x", modifiers: [.control, .shift])
    // The ones taken from the keyboard; Return alone stays the search field's.
    static let taken = [optionEnter, commandEnter, commandO, shiftCommandP, controlX, controlShiftX]

    init(key: String, modifiers: NSEvent.ModifierFlags) {
        self.key = key
        self.modifiers = modifiers
    }

    init(_ event: NSEvent) {
        key = [36, 76].contains(event.keyCode) ? "↵" : event.keyCode == 49 ? "␣" : (event.charactersIgnoringModifiers ?? "").lowercased()
        modifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])
    }

    // In the order macOS menus show them.
    var caps: [String] {
        [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { modifiers.contains($0.0) }.map(\.1) + [key.uppercased()]
    }
}

// A shortcut pressed while the card has the keyboard, for the footer to run; each press is new.
private struct PressedKey: Equatable {
    let key: ActionKey
    let id = UUID()
}

// A shortcut's keys, each in a small cap.
private struct Keycaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.7))
                    .frame(minWidth: 16, minHeight: 16)
                    .background(Color.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
    }
}

// The bar under the shelf's and the clipboard's content: the main action and Actions, each with its keys, so the
// keyboard's options are in sight and the mouse can reach them too.
private struct TabFooter: View {
    let primary: String
    let trigger: Int   // bumped by ⌘K
    @Binding var menu: [[TabAction]]?
    let pressed: PressedKey?
    let reduceMotion: Bool
    let submit: () -> Void
    let actions: () -> [[TabAction]]   // in groups: for the chosen result, then for the whole tab

    // Across the card's whole width, over the bottom of the list, which scrolls on under the blur.
    var body: some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)
            button(primary, keys: ["↵"], action: submit)
            button("Actions", keys: ["⌘", "K"], action: toggle)
        }
        .padding(.horizontal, PillView.margin)
        .frame(height: Pill.footer)
        .background {
            ZStack {
                Blur()
                Color.black.opacity(0.35)   // as dark as the card, so only what passes under it shows
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1) }
        .onChange(of: trigger, toggle)
        .onChange(of: pressed) {
            guard let pressed, let action = actions().joined().first(where: { $0.key == pressed.key }) else { return }
            menu = nil
            action.run()
        }
    }

    private func toggle() {
        let groups = actions().filter { !$0.isEmpty }
        menu = menu == nil && !groups.isEmpty ? groups : nil
    }

    private func button(_ title: String, keys: [String], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .lineLimit(1)
                Keycaps(keys: keys)
            }
            .padding(.leading, 10)
            .padding(.trailing, 5)
            .frame(height: 26)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(Press(reduceMotion: reduceMotion))
        .focusable(false)   // the keyboard stays in the search field
    }
}

// The window's own content blurred, behind the footer.
private struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// The Actions list, over the card above the Actions button: what can be done with the chosen result, then with the
// whole tab. Typing narrows it, ↑ and ↓ move, Return runs, Esc or ⌘K closes (the pill's key monitor sends them);
// the mouse works too.
private struct ActionList: View {
    static let width: CGFloat = 300   // "Paste as Plain Text to", an app's name and the shortcut
    let groups: [[TabAction]]
    let query: String
    @Binding var index: Int
    let tint: Color
    let run: (TabAction) -> Void

    // The actions whose names hold what was typed, still in their groups.
    static func shown(_ groups: [[TabAction]], query: String) -> [[TabAction]] {
        guard !query.isEmpty else { return groups }
        return groups.map { $0.filter { $0.title.localizedCaseInsensitiveContains(query) } }.filter { !$0.isEmpty }
    }

    var body: some View {
        let groups = Self.shown(groups, query: query), all = groups.flatMap { $0 }
        VStack(alignment: .leading, spacing: 2) {
            if groups.isEmpty {
                Text("No actions")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.5))
                    .padding(.horizontal, 8)
                    .frame(height: 26)
            }
            ForEach(groups.indices, id: \.self) { group in
                if group > 0 {
                    Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, 6).padding(.vertical, 3)
                }
                ForEach(groups[group]) { action in
                    let at = all.firstIndex { $0.id == action.id } ?? 0
                    Button { run(action) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: action.symbol).font(.system(size: 11, weight: .semibold)).frame(width: 16)
                            Text(action.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Spacer(minLength: 0)
                            if let key = action.key { Keycaps(keys: key.caps) }
                        }
                        .foregroundStyle(action.destructive ? Color(nsColor: .systemRed) : Color.primary.opacity(0.9))
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                        .background(at == index ? tint.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .onHover { if $0 { index = at } }
                }
            }
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, -5).padding(.top, 3)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .semibold)).opacity(0.5)
                Text(query.isEmpty ? "Search actions…" : query)
                    .font(.system(size: 12, weight: .medium))
                    .opacity(query.isEmpty ? 0.4 : 0.9)
                    .lineLimit(1)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 8)
            .frame(height: 26)
        }
        .padding(5)
        .frame(width: Self.width)
        .background {
            // A menu's own thick material on macOS 26 and later, so it reads over the glass card; solid before it.
            if #available(macOS 26, *) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.thickMaterial)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.13))
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) }
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
    }
}

// The pane beside the shelf's and the clipboard's list: what the chosen or
// pointed-at item holds, large, then its name and a line of details under it.
private struct PreviewPane<Content: View>: View {
    let title: String
    let details: [String]
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 4) {
            content()
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 8)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .truncationMode(.middle)
            // Spaces inside a detail don't break, so a second line starts between details, never inside a date.
            Text(details.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: " · "))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.65))
                .lineLimit(2)
        }
        .multilineTextAlignment(.center)
        .padding(12)
        .frame(width: Pill.previewWidth)
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// A copy in the pane: the image itself, the text with its styling, a link's site, a colour, or the file it names.
private struct CopyPreview: View {
    let copy: Copy
    let tint: Color
    @State private var image: NSImage?        // decoded once, at the pane's size
    @State private var styled: AttributedString?

    var body: some View {
        if copy.files.count == 1, let file = copy.files.first {
            FilePreview(file: file)
        } else {
            PreviewPane(title: facts[0], details: Array(facts.dropFirst())) {
                switch Clipboard.kind(of: copy) {
                case .image:
                    if let image {
                        Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                case .color(let color):
                    Circle().fill(Color(nsColor: color)).frame(width: 64, height: 64)
                        .overlay { Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1) }
                case .link:
                    VStack(spacing: 8) {
                        Image(systemName: "globe").font(.system(size: 28, weight: .light)).foregroundStyle(tint)
                        Text(copy.text).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.primary.opacity(0.85))
                            .multilineTextAlignment(.center).lineLimit(4)
                    }
                case .files:
                    Image(systemName: "doc.on.doc").font(.system(size: 28, weight: .light)).foregroundStyle(Color.primary.opacity(0.6))
                case .rich, .text:
                    Text(styled ?? AttributedString(String(copy.text.prefix(600))))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.85))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .clipped()
                }
            }
            .task(id: copy.id) {
                image = copy.imageData.flatMap { Copy.thumbnail($0, longestSide: Int(Pill.previewWidth) * 2) }
                styled = nil
                // Its fonts and weights, in the pane's own colour: a copy's black text would vanish on the dark card.
                if copy.isRich, let rtf = copy.items.first?[NSPasteboard.PasteboardType.rtf.rawValue],
                   let text = NSAttributedString(rtf: rtf, documentAttributes: nil),
                   var shown = try? AttributedString(text.attributedSubstring(from: NSRange(location: 0, length: min(text.length, 600))),
                                                     including: \.appKit) {
                    shown.appKit.foregroundColor = nil
                    shown.appKit.backgroundColor = nil
                    styled = shown
                }
            }
        }
    }

    // Its kind, then what tells this one apart.
    private var facts: [String] {
        switch Clipboard.kind(of: copy) {
        case .image: ["Image"] + (copy.picture.map { ["\($0.width) × \($0.height)"] } ?? [])
        case .color: ["Colour", copy.text.trimmingCharacters(in: .whitespacesAndNewlines)]
        case .link: ["Link"] + (URL(string: copy.text.trimmingCharacters(in: .whitespacesAndNewlines))?.host.map { [$0] } ?? [])
        case .files: ["Files", "\(copy.files.count) files"]
        case .rich: ["Rich text", "\(copy.text.count) characters"]
        case .text: ["Text", "\(copy.text.count) characters"]
        }
    }
}

// A file in the pane: macOS's own thumbnail of it (a page, a picture, a document's first lines), its kind and size.
private struct FilePreview: View {
    let file: URL
    @State private var thumbnail: NSImage?

    var body: some View {
        PreviewPane(title: file.lastPathComponent, details: details) {
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFit()
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().frame(width: 64, height: 64)
            }
        }
        .task(id: file) {
            thumbnail = nil
            let request = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: Pill.previewWidth, height: 150), scale: 2,
                                                       representationTypes: .thumbnail)
            thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
    }

    // Its kind, size and when it last changed.
    private var details: [String] {
        let values = try? file.resourceValues(forKeys: [.localizedTypeDescriptionKey, .fileSizeKey, .contentModificationDateKey])
        return [values?.localizedTypeDescription ?? "File"]
            + (values?.fileSize.map { [ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)] } ?? [])
            + (values?.contentModificationDate.map { [$0.formatted(date: .abbreviated, time: .omitted)] } ?? [])
    }
}

// What a tab says when a search finds nothing in it.
private func noMatches(_ query: String) -> some View {
    Text("Nothing matches “\(query)”")
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Color.primary.opacity(0.65))
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
}

// The shelf tab: its tools, then the parked files in a row. Click one to open it, drag it out to use it,
// the cross to take it off.
private struct ShelfView: View {
    @ObservedObject var shelf: Shelf
    @Binding var query: String
    @Binding var selection: Int
    let held: Bool
    let focus: Int
    let actions: Int
    @Binding var menu: [[TabAction]]?
    let pressed: PressedKey?
    let dropping: Bool
    let tint: Color
    let reduceMotion: Bool
    let onDismiss: () -> Void

    @State private var hovered: URL?   // the file under the pointer, shown beside the files

    // The file the keyboard is on, while a shortcut holds the card open.
    private var chosen: URL? { held && !found.isEmpty ? found[min(selection, found.count - 1)] : nil }
    // What Return and the Actions list act on: the chosen file, or the first one found.
    private var target: URL? { chosen ?? found.first }

    private var found: [URL] {
        query.isEmpty ? shelf.files : shelf.files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: Pill.tilesGap) {
            TabTools(prompt: "Search files", query: $query, selection: $selection, results: found.count, focus: focus,
                     remove: "Remove all", nothingToSearch: shelf.files.isEmpty, nothingToRemove: shelf.files.isEmpty,
                     reduceMotion: reduceMotion, submit: open) { shelf.removeAll() }
            if shelf.files.isEmpty {
                EmptySlot(symbol: "tray.and.arrow.down", title: "Drop files here",
                          detail: "They stay where they are. Drag one out to use it.", lit: dropping, tint: tint)
            } else if dropping {
                // Files held over a shelf that has some: the empty shelf's box, lit, in place of the files, filling their
                // room down to the card's bottom margin, since the footer gives way while they're held.
                EmptySlot(symbol: "tray.and.arrow.down", title: "Drop to add",
                          detail: "They stay where they are. Drag one out to use it.", lit: true, tint: tint)
                    .frame(height: PillLayout.clipList + Pill.underRows - PillView.margin)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else if found.isEmpty {
                noMatches(query)
            } else {
                HStack(alignment: .top, spacing: Pill.tilesGap) {
                    ScrollViewReader { grid in
                        ScrollView(showsIndicators: false) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                                ForEach(found, id: \.self) { file in
                                    Button { NSWorkspace.shared.open(file) } label: {
                                        VStack(spacing: 4) {
                                            Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().frame(width: 44, height: 44)
                                            Text(file.lastPathComponent)
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(Color.primary.opacity(0.8))
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        .padding(.horizontal, 6)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 84)
                                        .background(file == chosen || (menu != nil && file == target) ? tint.opacity(0.22) : Color.primary.opacity(0.06),
                                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(Press(reduceMotion: reduceMotion))
                                    .accessibilityLabel("Open \(file.lastPathComponent)")
                                    .onDrag { NSItemProvider(contentsOf: file) ?? NSItemProvider() }
                                    .overlay(alignment: .topLeading) {
                                        Button { preview(file) } label: {
                                            Image(systemName: "eye.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(Color.primary.opacity(0.5))
                                                .frame(width: 22, height: 22)
                                        }
                                        .buttonStyle(Press(reduceMotion: reduceMotion))
                                        .accessibilityLabel("Quick Look \(file.lastPathComponent)")
                                    }
                                    .overlay(alignment: .topTrailing) {
                                        Button { shelf.remove(file) } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(Color.primary.opacity(0.5))
                                                .frame(width: 22, height: 22)
                                        }
                                        .buttonStyle(Press(reduceMotion: reduceMotion))
                                        .accessibilityLabel("Remove \(file.lastPathComponent) from the shelf")
                                    }
                                    .help(file.path)
                                    .id(file)
                                    .onHover { inside in
                                        if inside { hovered = file } else if hovered == file { hovered = nil }
                                    }
                                }
                            }
                        }
                        .contentMargins(.bottom, Pill.underRows, for: .scrollContent)
                        .frame(maxWidth: .infinity)   // the grid takes all the room the preview leaves
                        .onChange(of: chosen) { if let chosen { grid.scrollTo(chosen) } }   // keep the keyboard's file in view
                    }
                    // The file under the pointer, else the one Return would open.
                    if let shown = hovered.flatMap({ found.contains($0) ? $0 : nil }) ?? target {
                        FilePreview(file: shown).padding(.bottom, Pill.underRows)
                    }
                }
            }
        }
        .padding(.top, Pill.tilesGap)
        .padding(.bottom, found.isEmpty ? PillView.margin : 0)
        .overlay(alignment: .bottom) {
            // Only with something listed to act on; until then the drop zone takes its room.
            if !found.isEmpty, !dropping {
                TabFooter(primary: "Open", trigger: actions, menu: $menu, pressed: pressed, reduceMotion: reduceMotion, submit: open) {
                    target.map { file in [
                        [
                            TabAction("Open", "arrow.up.forward.app", key: .enter) { NSWorkspace.shared.open(file); onDismiss() },
                            TabAction("Show in Finder", "folder", key: .commandEnter) {
                                NSWorkspace.shared.activateFileViewerSelecting([file])
                                onDismiss()
                            },
                            TabAction("Quick Look", "eye", key: .space) { preview(file) },
                        ],
                        [
                            TabAction("Remove", "xmark", key: .controlX, destructive: true) {
                                withAnimation(reduceMotion ? nil : PillView.open) { shelf.remove(file) }
                            },
                            TabAction("Remove all", "trash", key: .controlShiftX, destructive: true) {
                                withAnimation(reduceMotion ? nil : PillView.open) { shelf.removeAll() }
                            },
                        ],
                    ] } ?? []
                }
                .padding(.horizontal, -PillView.margin)
            }
        }
    }

    // Quick Look on a file, with the others found to step through.
    private func preview(_ file: URL) {
        let files = found, index = files.firstIndex(of: file) ?? 0
        selection = index
        QuickLook.shared.show(count: files.count, at: index, item: { files[$0] }) { selection = $0 }
    }

    // Return, or the footer's Open: the chosen file, or the first one found.
    private func open() {
        guard let file = target else { return }
        NSWorkspace.shared.open(file)
        onDismiss()
    }
}

// The clipboard tab: its tools, then the newest copies, the pinned ones and the earlier ones, each marked by
// what it is. Click one to copy it again and paste it; its pin keeps it, its cross deletes it. Clear all leaves the pinned ones.
private struct ClipboardView: View {
    @ObservedObject var clipboard: Clipboard
    @Binding var query: String
    @Binding var selection: Int
    let held: Bool
    let focus: Int
    let actions: Int
    @Binding var menu: [[TabAction]]?
    let pressed: PressedKey?
    let canPaste: Bool
    let tint: Color
    let reduceMotion: Bool
    let onPaste: (Copy, Bool) -> Void
    let onDismiss: () -> Void
    @AppStorage(Clipboard.pasteKey) private var pastingOn = true
    @State private var hovered: Copy.ID?   // the row under the pointer, shown beside the list

    // A pick is pasted when pasting is on and the app in front has a place to type; otherwise it's only copied.
    private var pastes: Bool { pastingOn && canPaste }

    // The newest copies, the pinned ones, then the earlier ones: the last copy is on top for Return, and the pins
    // stay near it however long the history grows.
    private var sections: (latest: [Copy], pinned: [Copy], earlier: [Copy]) {
        let recent = found(in: clipboard.items)
        return (Array(recent.prefix(PillLayout.clipLatest)), found(in: clipboard.pinned), Array(recent.dropFirst(PillLayout.clipLatest)))
    }

    // Everything listed, in the order shown; and the copy the keyboard is on, while a shortcut holds the card open.
    private var listed: [Copy] { sections.latest + sections.pinned + sections.earlier }
    private var chosen: Copy? { held && !listed.isEmpty ? listed[min(selection, listed.count - 1)] : nil }
    // What Return and the Actions list act on: the chosen copy, or the newest one found.
    private var target: Copy? { chosen ?? listed.first }

    private func found(in copies: [Copy]) -> [Copy] {
        query.isEmpty ? copies : copies.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: Pill.tilesGap) {
            TabTools(prompt: "Search copies", query: $query, selection: $selection, results: listed.count, focus: focus,
                     remove: "Clear all", nothingToSearch: clipboard.all.isEmpty, nothingToRemove: clipboard.items.isEmpty,
                     reduceMotion: reduceMotion, submit: paste) { clipboard.clear() }
            if clipboard.all.isEmpty {
                EmptySlot(symbol: "doc.on.clipboard", title: "Nothing copied yet",
                          detail: "What you copy shows up here. Click one to use it again.", tint: tint)
            } else if found(in: clipboard.all).isEmpty {
                noMatches(query)
            } else {
                // Sections are named only once something is pinned; until then it's one list, newest first.
                let sections = sections, named = !clipboard.pinned.isEmpty
                HStack(alignment: .top, spacing: Pill.tilesGap) {
                    ScrollViewReader { list in
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: PillLayout.clipGap) {
                                section(sections.latest, named ? ("clock", "Recent") : nil)
                                section(sections.pinned, named ? ("pin.fill", "Pinned") : nil)
                                section(sections.earlier, named ? ("clock.arrow.circlepath", "Earlier") : nil)
                            }
                        }
                        // Room under the rows for the footer, which scrolling to a row also keeps clear of.
                        .contentMargins(.bottom, Pill.underRows, for: .scrollContent)
                        .onChange(of: chosen?.id) { if let id = chosen?.id { list.scrollTo(id) } }   // keep the keyboard's row in view
                    }
                    // The row under the pointer, else the one Return would take.
                    if let shown = listed.first(where: { $0.id == hovered }) ?? target {
                        CopyPreview(copy: shown, tint: tint).padding(.bottom, Pill.underRows)
                    }
                }
            }
        }
        .padding(.top, Pill.tilesGap)
        .padding(.bottom, listed.isEmpty ? PillView.margin : 0)
        .overlay(alignment: .bottom) {
            if !listed.isEmpty {
                TabFooter(primary: primary, trigger: actions, menu: $menu, pressed: pressed, reduceMotion: reduceMotion, submit: paste) {
                    target.map { copy in [
                        // Using it: pasted, pasted plain, or only copied.
                        [TabAction(primary, "doc.on.clipboard", key: .enter) { onPaste(copy, false) }]
                            + (copy.isRich ? [
                                TabAction(title(plain: true), "textformat", key: .optionEnter) { onPaste(copy, true) },
                            ] : [])
                            + (pastes ? [
                                TabAction("Copy to Clipboard", "doc.on.doc", key: .commandEnter) {
                                    clipboard.copy(copy, plain: false)
                                    onDismiss()
                                },
                            ] : []),
                        [TabAction("Quick Look", "eye", key: .space) { preview(copy) }]
                            + (link(copy).map { url in [
                                TabAction("Open in Browser", "globe", key: .commandO) { NSWorkspace.shared.open(url); onDismiss() },
                            ] } ?? []),
                        [
                            TabAction(clipboard.isPinned(copy) ? "Unpin" : "Pin", clipboard.isPinned(copy) ? "pin.slash" : "pin",
                                      key: .shiftCommandP) {
                                pin(copy)
                            },
                        ],
                        [
                            TabAction("Delete", "xmark", key: .controlX, destructive: true) {
                                withAnimation(reduceMotion ? nil : PillView.open) { clipboard.remove(copy) }
                            },
                        ] + (clipboard.items.isEmpty ? [] : [
                            TabAction("Clear all", "trash", key: .controlShiftX, destructive: true) {
                                withAnimation(reduceMotion ? nil : PillView.open) { clipboard.clear() }
                            },
                        ]),
                    ] } ?? []
                }
                .padding(.horizontal, -PillView.margin)
            }
        }
    }

    // A copied web link, to open.
    private func link(_ copy: Copy) -> URL? {
        guard Clipboard.kind(of: copy) == .link else { return nil }
        return URL(string: copy.text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // The footer's button and the first action, worded the same.
    private var primary: String { title(plain: false) }

    // A paste names where it lands: the app in front, which keeps the focus while the pill is used.
    private func title(plain: Bool) -> String {
        let action = (pastes ? "Paste" : "Copy") + (plain ? " as Plain Text" : "")
        guard pastes, let app = NSWorkspace.shared.frontmostApplication?.localizedName else { return action }
        return "\(action) to \(app)"
    }

    // Quick Look on a copy, with the rest of the list to step through; each gets a file only when shown.
    private func preview(_ copy: Copy) {
        let copies = listed, index = copies.firstIndex { $0.id == copy.id } ?? 0
        selection = index
        QuickLook.shared.show(count: copies.count, at: index, item: { Clipboard.previewFile(for: copies[$0]) }) { selection = $0 }
    }

    // Pinning moves a copy between sections; the keyboard stays on it, so pressing the shortcut again unpins it.
    private func pin(_ copy: Copy) {
        withAnimation(reduceMotion ? nil : PillView.open) { clipboard.togglePin(copy) }
        if held, let row = listed.firstIndex(where: { $0.id == copy.id }) { selection = row }
    }

    // Return, or the footer's main button: the chosen copy, or the newest one found.
    private func paste() {
        guard let copy = target else { return }
        onPaste(copy, false)
    }

    @ViewBuilder private func section(_ copies: [Copy], _ header: (symbol: String, title: String)?) -> some View {
        if !copies.isEmpty {
            if let header { self.header(header.symbol, header.title) }
            ForEach(copies) { copy in row(copy).id(copy.id) }
        }
    }

    private func header(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
            Text(title).font(.system(size: 10, weight: .semibold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.primary.opacity(0.65))
        .padding(.leading, 4)
        .frame(height: PillLayout.clipHeader)
    }

    private func row(_ copy: Copy) -> some View {
        let isPinned = clipboard.isPinned(copy), title = copy.title
        return HStack(spacing: 0) {
            Button { onPaste(copy, false) } label: {
                HStack(spacing: 8) {
                    mark(Clipboard.kind(of: copy)).frame(width: 18)
                    // One line of it: the first that has anything on it.
                    Text(title.split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) }.map(String.init) ?? title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.9))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                }
                .padding(.leading, 10)
                .frame(height: PillLayout.clipRow)
                .contentShape(Rectangle())
            }
            .buttonStyle(Press(reduceMotion: reduceMotion))
            .accessibilityLabel("Copy \(title)")
            .onHover { inside in   // on the row's main button: a hover on the whole row misses the buttons inside it
                if inside { hovered = copy.id } else if hovered == copy.id { hovered = nil }
            }
            Button {
                pin(copy)
            } label: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isPinned ? tint : Color.primary.opacity(0.4))
                    .frame(width: 28, height: PillLayout.clipRow)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Press(reduceMotion: reduceMotion))
            .accessibilityLabel(isPinned ? "Unpin" : "Pin")
            Button { preview(copy) } label: {
                Image(systemName: "eye")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.4))
                    .frame(width: 28, height: PillLayout.clipRow)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Press(reduceMotion: reduceMotion))
            .accessibilityLabel("Quick Look")
            Button {
                withAnimation(reduceMotion ? nil : PillView.open) { clipboard.remove(copy) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.primary.opacity(0.4))
                    .frame(width: 28, height: PillLayout.clipRow)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Press(reduceMotion: reduceMotion))
            .accessibilityLabel("Delete")
        }
        .background(copy.id == chosen?.id || (menu != nil && copy.id == target?.id) ? tint.opacity(0.22) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // A link, a colour shown as itself, styled or plain text, files, or the image itself.
    @ViewBuilder private func mark(_ kind: Clipboard.Kind) -> some View {
        switch kind {
        case .link:
            Image(systemName: "link").font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
        case .color(let color):
            Circle().fill(Color(nsColor: color)).frame(width: 12, height: 12).overlay { Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1) }
        case .text:
            Image(systemName: "text.alignleft").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.5))
        case .rich:
            Image(systemName: "textformat").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.5))
        case .files:
            Image(systemName: "doc").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.5))
        case .image(let thumbnail):
            Image(nsImage: thumbnail).resizable().scaledToFill().frame(width: 18, height: 18)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }
}

// The card's last row: one small tile per thing worth a glance. Only this view redraws as readings change.
private struct Tiles: View {
    static let height: CGFloat = 64
    static let spacing: CGFloat = 8
    static let row = PillLayout.cardWidth - 2 * PillView.margin   // the whole row's width

    @ObservedObject var glance: Glance
    @ObservedObject var countdown: Countdown
    let tint: Color
    let reduceMotion: Bool
    @AppStorage(CardPart.calendar.rawValue) private var showsCalendar = true
    @AppStorage(CardPart.mac.rawValue) private var showsMac = true
    @AppStorage(CardPart.timer.rawValue) private var showsTimer = true
    @AppStorage(Countdown.presetKeys[0]) private var first = Countdown.presetDefaults[0]
    @AppStorage(Countdown.presetKeys[1]) private var second = Countdown.presetDefaults[1]
    @AppStorage(Countdown.presetKeys[2]) private var third = Countdown.presetDefaults[2]

    // The event and the timer take one share of the row each, the Mac's rings two. The tiles that show split the
    // whole row in those shares, so one turned off in Settings, or the calendar refused, leaves no gap.
    var body: some View {
        HStack(spacing: Self.spacing) {
            if showsEvent { calendar }
            if showsMac { mac }
            if showsTimer { timer }
        }
    }

    private var showsEvent: Bool { showsCalendar && [.notDetermined, .fullAccess].contains(glance.calendar) }

    private func width(shares: Int) -> CGFloat {
        let tiles = [showsEvent, showsMac, showsTimer].filter { $0 }.count
        let all = (showsEvent ? 1 : 0) + (showsMac ? 2 : 0) + (showsTimer ? 1 : 0)
        return (Self.row - CGFloat(tiles - 1) * Self.spacing) / CGFloat(all) * CGFloat(shares)
    }

    // How busy the Mac is, one ring each: processor, graphics, memory, disk.
    private var mac: some View {
        HStack(spacing: 6) {
            ring("CPU", "Processor", glance.mac.processor)
            if let graphics = glance.mac.graphics { ring("GPU", "Graphics", graphics) }
            if let memory = glance.mac.memory { ring("MEM", "Memory", memory) }
            if let disk = glance.mac.disk { ring("SSD", "Disk", disk) }
        }
        .padding(.horizontal, 10)
        .frame(width: width(shares: 2), height: Self.height)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // The ring fills clockwise from the top; the number and a short label sit inside it.
    private func ring(_ short: String, _ name: String, _ percent: Int) -> some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.16), lineWidth: 3)
            Circle()
                .trim(from: 0, to: CGFloat(percent) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -1) {
                Text("\(percent)").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(Color.primary)
                    + Text("%").font(.system(size: 7, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.7))
                Text(short).font(.system(size: 6.5, weight: .bold)).foregroundStyle(Color.primary.opacity(0.65))
            }
        }
        .frame(width: 46, height: 46)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(percent) percent")
    }

    // The next event; before that, a button to let the app read the calendar. Hidden once access is refused.
    @ViewBuilder private var calendar: some View {
        switch glance.calendar {
        case .fullAccess:
            if let event = glance.event {
                TimelineView(.everyMinute) { context in
                    tile("calendar", "Next", event.title, event.when(at: context.date))
                }
            } else {
                tile("calendar", "Next", "Nothing", "in the next day")
            }
        case .notDetermined:
            box {
                caption("calendar", "Next")
                Button("Show events") { glance.askForCalendar() }
                    .buttonStyle(Press(reduceMotion: reduceMotion))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.9))
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Color.primary.opacity(0.1), in: Capsule())
                    .padding(.top, 5)
            }
        default:
            EmptyView()
        }
    }

    // Minutes to start a timer and the moon to start a focus session; while one runs, its time and a way out.
    @ViewBuilder private var timer: some View {
        if let session = countdown.session {
            box {
                caption(session.focus ? "moon.stars.fill" : "timer", session.focus ? "Focus" : "Timer")
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    value(Countdown.text(remaining: session.end.timeIntervalSince(context.date)))
                }
                Button("Cancel") { countdown.cancel() }
                    .buttonStyle(Press(reduceMotion: reduceMotion))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
            }
        } else {
            box {
                caption("timer", "Timer")
                HStack(spacing: 3) {
                    ForEach(Array([first, second, third].enumerated()), id: \.offset) { _, minutes in
                        start("\(minutes) minute timer") { countdown.start(minutes: minutes, focus: false) } label: {
                            Text("\(minutes)").font(.system(size: 11, weight: .semibold).monospacedDigit())
                        }
                    }
                    start("Focus session") { countdown.startFocus() } label: {
                        Image(systemName: "moon.stars.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
                    }
                }
                .padding(.top, 5)
            }
        }
    }

    private func start(_ name: String, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            label()
                .foregroundStyle(Color.primary.opacity(0.9))
                .frame(width: 26, height: 22)
                .background(Color.primary.opacity(0.1), in: Capsule())
        }
        .buttonStyle(Press(reduceMotion: reduceMotion))
        .accessibilityLabel(name)
    }

    private func tile(_ symbol: String, _ name: String, _ value: String, _ detail: String?) -> some View {
        box {
            caption(symbol, name)
            self.value(value)
            if let detail {
                Text(detail).font(.system(size: 10, weight: .medium).monospacedDigit()).foregroundStyle(Color.primary.opacity(0.65)).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func caption(_ symbol: String, _ name: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
            Text(name).font(.system(size: 10, weight: .medium)).foregroundStyle(Color.primary.opacity(0.65)).lineLimit(1)
        }
    }

    private func value(_ text: String) -> some View {
        Text(text).font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundStyle(Color.primary).lineLimit(1)
    }

    private func box(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3, content: content)
            .padding(10)
            .frame(width: width(shares: 1), height: Self.height, alignment: .topLeading)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// The visualizer as light: one smooth wave along the pill's lower edge, low notes on the left, rising with the
// sound and fading upwards. Only this view redraws as it moves.
private struct Glow: View {
    @ObservedObject var tap: AudioTap
    let tint: Color
    let bar: CGFloat   // the pill's height: the wave is sized to it, so a thin menu bar pill isn't flooded

    var body: some View {
        Wave(levels: tap.levels.map { CGFloat($0) })
            .fill(LinearGradient(colors: [tint.opacity(0), tint.opacity(0.45)], startPoint: .top, endPoint: .bottom))
            .frame(height: bar * 0.5)
            .blur(radius: bar * 0.05)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// A curve through one height per band, flat at each so it reads as a wave, falling to nothing at both ends.
private struct Wave: Shape {
    let levels: [CGFloat]   // 0…1, left to right

    func path(in rect: CGRect) -> Path {
        let heights = [0] + levels + [0]
        let step = rect.width / CGFloat(heights.count - 1)
        let points = heights.enumerated().map { CGPoint(x: rect.minX + CGFloat($0.offset) * step, y: rect.maxY - $0.element * rect.height) }
        var path = Path()
        path.move(to: points[0])
        for (from, to) in zip(points, points.dropFirst()) {
            let middle = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
        }
        path.closeSubpath()
        return path
    }
}

// Bars that follow what's playing, low notes on the left: thin, rounded,
// growing both ways from the middle. Only this view redraws as they move.
private struct Visualizer: View {
    @ObservedObject var tap: AudioTap

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tap.levels.indices, id: \.self) { i in
                Capsule().frame(width: 2, height: 3 + CGFloat(tap.levels[i]) * 11)
            }
        }
        .animation(.linear(duration: 0.05), value: tap.levels)   // eases between the ~47 readings a second
        .frame(height: 14)
    }
}

// Buttons give a little while held.
private struct Press: ButtonStyle {
    let reduceMotion: Bool
    var held: Binding<Bool>?   // tells parts drawn outside the button, like the travelling icon, to press with it
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(reduceMotion ? nil : PillView.press, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { held?.wrappedValue = $1 }
    }
}

// The player's title, drawn by SwiftUI so the entrance blur reaches it. Static when it fits,
// otherwise it scrolls like the bar's marquee: 32 points a second, a dot between repeats, faded edges.
private struct Title: View {
    let text: String
    let reduceMotion: Bool
    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    private let gap: CGFloat = 30

    var body: some View {
        let scrolls = textWidth > boxWidth && !reduceMotion
        Color.clear
            .frame(height: 18)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { boxWidth = $0 }
            .overlay(alignment: .leading) {
                TimelineView(.animation(paused: !scrolls)) { context in
                    let cycle = textWidth + gap
                    let shift = scrolls ? CGFloat(context.date.timeIntervalSinceReferenceDate * 32).truncatingRemainder(dividingBy: cycle) : 0
                    HStack(spacing: 0) {
                        label
                        if scrolls {
                            Circle().fill(Color.primary).frame(width: 4, height: 4).frame(width: gap)
                            label
                        }
                    }
                    .offset(x: -shift)
                }
            }
            .mask {
                if scrolls {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                           .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                } else {
                    Color.black
                }
            }
            .background(alignment: .leading) {
                label.hidden().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
            }
    }

    private var label: some View {
        Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.primary).lineLimit(1).fixedSize()
    }
}

// Static text when it fits, otherwise a marquee with faded edges.
private struct Marquee: NSViewRepresentable {
    let text: NSAttributedString
    let color: NSColor
    let reduceMotion: Bool

    func makeNSView(context: Context) -> MarqueeView { MarqueeView() }

    func updateNSView(_ view: MarqueeView, context: Context) {
        view.update(text: text, color: color, reduceMotion: reduceMotion)
    }
}

private final class MarqueeView: NSView {
    private var text = NSAttributedString()
    private var color = NSColor.white
    private var reduceMotion = false
    private var filled: (NSAttributedString, CGSize)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer!.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func update(text: NSAttributedString, color: NSColor, reduceMotion: Bool) {
        self.text = text
        self.color = color
        self.reduceMotion = reduceMotion
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard filled?.0 != text || filled?.1 != bounds.size else { return }
        filled = (text, bounds.size)
        fill()
    }

    private func fill() {
        layer!.sublayers?.forEach { $0.removeFromSuperlayer() }
        layer!.mask = nil
        let font = text.length > 0 ? text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? Pill.font : Pill.font
        // Core Text measures fallback fonts too (Myanmar needs ~24pt, Latin 13pt); NSAttributedString.size()
        // doesn't. Every string sits on the baseline that centres Latin text, so both sides line up.
        let line = CTLineCreateWithAttributedString(text)
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let tw = ceil(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        let h = bounds.height
        let baseline = (h - font.ascender + font.descender) / 2 - font.descender
        let overflows = tw > bounds.width
        let scrolls = overflows && !reduceMotion
        let gap: CGFloat = 30
        let copies = scrolls ? Int(ceil(bounds.width / (tw + gap))) + 1 : 1
        let strip = CALayer()
        strip.frame = CGRect(x: overflows || scrolls ? 0 : (bounds.width - tw) / 2, y: 0,
                             width: (tw + gap) * CGFloat(copies), height: h)
        for i in 0..<copies {
            let t = CATextLayer()
            t.string = text
            t.contentsScale = window?.backingScaleFactor ?? 2
            t.frame = CGRect(x: (tw + gap) * CGFloat(i), y: baseline - descent, width: tw + 2, height: ceil(ascent + descent))
            strip.addSublayer(t)
            if scrolls {   // separator dot in the gap between repeats
                let d = CALayer()
                d.backgroundColor = color.cgColor
                d.cornerRadius = 2
                d.frame = CGRect(x: (tw + gap) * CGFloat(i) + tw + gap / 2 - 2, y: (h - 5) / 2, width: 4, height: 4)
                strip.addSublayer(d)
            }
        }
        layer!.addSublayer(strip)
        guard overflows || scrolls else { return }
        let fade = CAGradientLayer()
        fade.frame = bounds
        fade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        fade.locations = [0, 0.08, 0.92, 1]
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        layer!.mask = fade
        guard scrolls else { return }
        let scroll = CABasicAnimation(keyPath: "transform.translation.x")
        scroll.fromValue = 0
        scroll.toValue = -(tw + gap)
        scroll.duration = Double(tw + gap) / 32.0
        scroll.repeatCount = .infinity
        scroll.timingFunction = CAMediaTimingFunction(name: .linear)
        strip.add(scroll, forKey: "marquee")
    }
}


