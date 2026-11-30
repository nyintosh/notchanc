// Settings window: a sidebar of areas and, beside it, the chosen area's grouped rows. Everything is stored in
// UserDefaults; AppDelegate and the pill apply changes as they land.

import CoreBluetooth
import EventKit
import ServiceManagement
import Sparkle
import SwiftUI

final class SettingsWindow {
    private var window: NSWindow?
    private let updater: SPUUpdater

    init(updater: SPUUpdater) { self.updater = updater }

    // `pane` is the one it opens on when the window is first made. The sidebar is AppKit's own split view item, so
    // it looks and behaves as the system's settings sidebars do (floating glass on macOS 26 and later).
    func show(_ pane: Pane = .general) {
        if window == nil {
            let choice = PaneChoice(pane)
            let sidebar = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: SettingsSidebar(choice: choice)))
            sidebar.canCollapse = false
            sidebar.minimumThickness = Self.sidebarWidth
            sidebar.maximumThickness = Self.sidebarWidth
            let detail = NSSplitViewItem(viewController: NSHostingController(rootView: SettingsDetail(choice: choice, updater: updater)))
            detail.titlebarSeparatorStyle = .none
            let split = NSSplitViewController()
            split.splitViewItems = [sidebar, detail]
            let w = NSWindow(contentViewController: split)
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            // No toolbar: there is nothing to put in it, and its empty band would sit over every pane. Each pane opens
            // with its own header instead, as in System Settings.
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.setContentSize(Self.size)
            w.isReleasedWhenClosed = false
            choice.onChange = { [weak w] in w?.title = $0.title }
            w.title = pane.title
            window = w
        }
        // Opens in the middle of the pointer's screen; an open window stays where it is.
        if let window, !window.isVisible { (NSScreen.underPointer ?? NSScreen.main)?.centre(window) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    static let sidebarWidth: CGFloat = 200
    static let size = NSSize(width: 700, height: 600)
}

// The chosen pane, shared by the sidebar and the pane beside it; the window's title follows it.
private final class PaneChoice: ObservableObject {
    @Published var pane: Pane { didSet { onChange?(pane) } }
    var onChange: ((Pane) -> Void)?

    init(_ pane: Pane) { self.pane = pane }
}

enum Pane: String, CaseIterable {
    case general, pill, card, focus, permissions, about

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .pill: "rectangle.topthird.inset.filled"
        case .card: "rectangle.grid.1x2.fill"
        case .focus: "moon.stars.fill"
        case .permissions: "hand.raised.fill"
        case .about: "info.circle.fill"
        }
    }

    // Under the pane's name in its header.
    var summary: String {
        switch self {
        case .general: "How NotchANC reads your AirPods, starts and updates, and shows in the menu bar."
        case .pill: "The colour and icon of each state, and the displays that show the pill."
        case .card: "What the card holds when the pill opens: status, tiles, tabs and their shortcuts."
        case .focus: "The quick timer's lengths, and a focus session that can run your Shortcuts."
        case .permissions: "What NotchANC may use on your Mac, and what each is for."
        case .about: ""
        }
    }

    // Each pane's icon is a white symbol on its own colour, as in System Settings.
    var color: Color {
        switch self {
        case .general, .about: .gray
        case .pill: .orange
        case .card: .teal
        case .focus: .indigo
        case .permissions: .blue
        }
    }

    // The app's own panes sit in a group under its name, after the ones that set up the pill.
    static let setup: [Pane] = [.general, .pill, .card, .focus]
    static let app: [Pane] = [.permissions, .about]
}

private struct PaneIcon: View {
    let pane: Pane
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: pane.symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(pane.color.gradient, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

// The top of a pane, as System Settings opens each of its panes: the icon, the name and what the pane is for.
private struct PaneHeader: View {
    let pane: Pane

    var body: some View {
        Section {
            VStack(spacing: 6) {
                PaneIcon(pane: pane, size: 44)
                Text(pane.title).font(.title2.weight(.bold))
                Text(pane.summary).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

private struct SettingsSidebar: View {
    @ObservedObject var choice: PaneChoice

    var body: some View {
        List(selection: Binding(get: { choice.pane }, set: { choice.pane = $0 ?? choice.pane })) {
            Section {
                ForEach(Pane.setup, id: \.self) { row($0) }
            }
            Section("NotchANC") {
                ForEach(Pane.app, id: \.self) { row($0) }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)   // the split view's own sidebar material shows through
    }

    private func row(_ pane: Pane) -> some View {
        Label { Text(pane.title) } icon: { PaneIcon(pane: pane) }
    }
}

private struct SettingsDetail: View {
    @ObservedObject var choice: PaneChoice
    let updater: SPUUpdater

    var body: some View {
        Group {
            switch choice.pane {
            case .general: GeneralPane(updater: updater)
            case .pill: PillPane()
            case .card: CardPane()
            case .focus: FocusPane()
            case .permissions: PermissionsPane()
            case .about: AboutPane(updater: updater)
            }
        }
        .formStyle(.grouped)
        // Up to the window's top edge, the form's own inset above the header: with no toolbar, the title bar's
        // height would only leave a blank band.
        .ignoresSafeArea(.container, edges: .top)
    }
}

private struct GeneralPane: View {
    let updater: SPUUpdater
    @AppStorage("automatic") private var automatic = true
    @AppStorage("hideMenuBarIcon") private var hideIcon = false
    @AppStorage("menuBarIcon") private var menuBarIcon = menuBarIcons[0]
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var autoUpdate: Bool

    init(updater: SPUUpdater) {
        self.updater = updater
        _autoUpdate = State(initialValue: updater.automaticallyChecksForUpdates)
    }

    var body: some View {
        Form {
            PaneHeader(pane: .general)
            Section("AirPods") {
                Toggle("Read the mode from AirPods", isOn: $automatic)
            }
            Section("System") {
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        guard on != (SMAppService.mainApp.status == .enabled) else { return }
                        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { NSSound.beep() }
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                Toggle("Check for updates automatically", isOn: $autoUpdate)
                    .onChange(of: autoUpdate) { _, on in updater.automaticallyChecksForUpdates = on }
            }
            Section {
                LabeledContent("Icon") {
                    IconPicker(selection: $menuBarIcon, icons: menuBarIcons, tint: .primary)
                        .disabled(hideIcon)
                }
                Toggle(isOn: $hideIcon) {
                    Text("Hide menu bar icon")
                    Text("Open NotchANC again to show this window.")
                }
            } header: {
                Text("Menu bar icon")
            } footer: {
                Text("While Noise Cancellation is on, it shows your Noise Cancellation icon.")
            }
        }
    }
}

private struct PillPane: View {
    @AppStorage(MediaVisibility.key) private var visibility = MediaVisibility.headphones
    @State private var hidden = Set(UserDefaults.standard.stringArray(forKey: "hiddenDisplays") ?? [])
    @State private var screens = NSScreen.screens

    var body: some View {
        Form {
            PaneHeader(pane: .pill)
            Section(PillMode.anc.label) {
                StyleEditor(mode: .anc)
            }
            Section(PillMode.media.label) {
                Picker("Show", selection: $visibility) {
                    ForEach(MediaVisibility.allCases, id: \.self) { Text($0.title) }
                }
                StyleEditor(mode: .media).disabled(visibility == .never)
            }
            Section("Show on") {
                ForEach(screens, id: \.self) { s in
                    Toggle(s.pillLayout().cutoutName.map { "\(s.localizedName) (\($0))" } ?? s.localizedName,
                           isOn: shown(s.uuid))
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = NSScreen.screens
        }
    }

    // Stores the hidden ones, so newly connected displays show the pill by default.
    private func shown(_ uuid: String) -> Binding<Bool> {
        Binding(get: { !hidden.contains(uuid) }, set: { on in
            if on { hidden.remove(uuid) } else { hidden.insert(uuid) }
            UserDefaults.standard.set(Array(hidden), forKey: "hiddenDisplays")
        })
    }
}

// What the open card holds: each tile and each extra tab can be turned off.
private struct CardPane: View {
    @AppStorage(CardPart.headphones.rawValue) private var headphones = true
    @AppStorage(CardPart.calendar.rawValue) private var calendar = true
    @AppStorage(CardPart.mac.rawValue) private var mac = true
    @AppStorage(CardPart.timer.rawValue) private var timer = true
    @AppStorage(CardPart.shelf.rawValue) private var shelf = true
    @AppStorage(CardPart.clipboard.rawValue) private var clipboard = true
    @AppStorage(Clipboard.pasteKey) private var paste = true

    var body: some View {
        Form {
            PaneHeader(pane: .card)
            Section("Status") {
                Toggle("Headphones battery", isOn: $headphones)
            }
            Section("Tiles") {
                Toggle("Next calendar event", isOn: $calendar)
                Toggle("Mac: processor, graphics, memory, disk", isOn: $mac)
                Toggle("Timer and focus", isOn: $timer)
            }
            Section("Tabs") {
                Toggle("File shelf", isOn: $shelf)
                Toggle(isOn: $clipboard) {
                    Text("Clipboard history")
                    Text("Kept in memory only, except what you pin. Never anything a password manager marks as secret.")
                }
                Toggle(isOn: $paste) {
                    Text("Paste the copy you pick")
                    Text("Into the app in front, as ⌘V would. macOS asks for Accessibility access the first time.")
                }
                .disabled(!clipboard)
            }
            Section {
                ShortcutRecorder(title: "Open the clipboard", part: .clipboard)
                ShortcutRecorder(title: "Open the shelf", part: .shelf)
            } header: {
                Text("Keyboard shortcuts")
            } footer: {
                Text("They work in any app. Type to search, ↑ and ↓ to choose, Return to paste or open, ⌘K for more actions, Esc to close.")
            }
        }
    }
}

// One shortcut: a button that shows it and, pressed, takes the next key combination as the new one.
private struct ShortcutRecorder: View {
    let title: String
    @AppStorage private var stored: String
    @State private var monitor: Any?

    init(title: String, part: CardPart) {
        self.title = title
        _stored = AppStorage(wrappedValue: Shortcut.defaults[part]?.stored ?? "", Shortcut.key(for: part))
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Button(monitor != nil ? "Press a shortcut…" : Shortcut(stored: stored)?.label ?? "None") {
                    monitor == nil ? record() : stop()
                }
                if !stored.isEmpty, monitor == nil {
                    Button { stored = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Remove the shortcut")
                }
            }
        }
        .onDisappear(perform: stop)
    }

    // Esc leaves it as it was; anything without ⌃, ⌥ or ⌘ is ignored and recording goes on.
    private func record() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let shortcut = Shortcut(event: event) {
                stored = shortcut.stored
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

private struct FocusPane: View {
    @AppStorage(Countdown.presetKeys[0]) private var first = Countdown.presetDefaults[0]
    @AppStorage(Countdown.presetKeys[1]) private var second = Countdown.presetDefaults[1]
    @AppStorage(Countdown.presetKeys[2]) private var third = Countdown.presetDefaults[2]
    @AppStorage(Countdown.focusMinutesKey) private var focusMinutes = Countdown.focusLengths[0]
    @AppStorage(Countdown.startShortcutKey) private var startShortcut = ""
    @AppStorage(Countdown.endShortcutKey) private var endShortcut = ""
    @State private var shortcuts: [String] = []

    var body: some View {
        Form {
            PaneHeader(pane: .focus)
            Section("Timer") {
                LabeledContent("First") { Stepper("\(first) minutes", value: $first, in: Countdown.presetRange) }
                LabeledContent("Second") { Stepper("\(second) minutes", value: $second, in: Countdown.presetRange) }
                LabeledContent("Third") { Stepper("\(third) minutes", value: $third, in: Countdown.presetRange) }
            }
            Section {
                Picker("Length", selection: $focusMinutes) {
                    ForEach(Countdown.focusLengths, id: \.self) { Text("\($0) minutes") }
                }
                shortcutPicker("When it starts, run", selection: $startShortcut)
                shortcutPicker("When it ends, run", selection: $endShortcut)
            } header: {
                Text("Focus session")
            } footer: {
                Text("macOS lets no app switch Focus, so pick Shortcuts that turn yours on and off.")
            }
        }
        .task { shortcuts = await Task.detached { Countdown.shortcuts() }.value }
    }

    // A chosen Shortcut that was since deleted stays listed, so the menu still shows what is stored.
    private func shortcutPicker(_ title: String, selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            Text("Nothing").tag("")
            ForEach(shortcuts.contains(selection.wrappedValue) || selection.wrappedValue.isEmpty
                    ? shortcuts : shortcuts + [selection.wrappedValue], id: \.self) { Text($0).tag($0) }
        }
    }
}

// Colour (swatches or any colour from the picker) and icon for one pill state.
private struct StyleEditor: View {
    let mode: PillMode
    @AppStorage private var color: String
    @AppStorage private var icon: String

    init(mode: PillMode) {
        self.mode = mode
        _color = AppStorage(wrappedValue: mode.defaults[mode.colorKey] as! String, mode.colorKey)
        _icon = AppStorage(wrappedValue: mode.defaults[mode.iconKey] as! String, mode.iconKey)
    }

    @Environment(\.colorScheme) private var scheme
    private var tint: Color { Color(nsColor: NSColor(hex: color) ?? .systemOrange) }
    // The icons in the state's colour; a grey (Monochrome) would vanish on a light window, so it takes the text's colour.
    private var mark: Color {
        NSColor(hex: color)?.usingColorSpace(.sRGB)?.saturationComponent == 0 && scheme == .light ? .primary : tint
    }

    var body: some View {
        LabeledContent("Colour") {
            HStack(spacing: 8) {
                ForEach(presets, id: \.hex) { preset in
                    Button { color = preset.hex } label: {
                        Circle().fill(Color(nsColor: NSColor(hex: preset.hex)!))
                            .frame(width: 18, height: 18)
                            .overlay { Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 0.5) }   // so the light one shows on a light window
                            .overlay { if color == preset.hex { Circle().stroke(.primary, lineWidth: 2).padding(-3) } }
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(preset.name)
                    .accessibilityLabel(preset.name)
                }
                ColorPicker("Custom color", selection: Binding(get: { tint }, set: { color = NSColor($0).hex }), supportsOpacity: false)
                    .labelsHidden()
                    .help("Any color")
            }
        }
        LabeledContent("Icon") {
            IconPicker(selection: $icon, icons: mode.icons, tint: mark)
        }
    }
}

// A row of SF Symbols; the chosen one gets a subtle background.
private struct IconPicker: View {
    @Binding var selection: String
    let icons: [String]
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(icons, id: \.self) { name in
                Button { selection = name } label: {
                    Image(systemName: name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 24)
                        .background(selection == name ? Color.primary.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(name)
                .accessibilityLabel(name)
            }
        }
    }
}

// What the app may use, each with its state and a way to allow it. Shown on the first launch too, so it can all be
// granted at once; the statuses are read again every second, since they change in System Settings.
private struct PermissionsPane: View {
    @AppStorage("askedAccessibility") private var askedAccessibility = false
    @AppStorage(AudioTap.askedKey) private var askedSystemAudio = false
    @AppStorage(AudioTap.heardKey) private var heardSystemAudio = false
    @AppStorage("askedFolders") private var askedFolders = false
    @State private var events = EKEventStore()
    @State private var bluetooth: CBCentralManager?   // made only to ask; macOS asks when the first one is made
    @State private var tap = AudioTap()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in form }
    }

    private var form: some View {
        Form {
            PaneHeader(pane: .permissions)
            Section {
                row("Accessibility", "Pastes the copy you pick into the app in front.", anchor: "Privacy_Accessibility",
                    allowed: AXIsProcessTrusted(), asked: askedAccessibility) {
                    askedAccessibility = true
                    _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
                }
                let calendar = EKEventStore.authorizationStatus(for: .event)
                row("Calendar", "Shows your next event in the card.", anchor: "Privacy_Calendars",
                    allowed: calendar == .fullAccess, asked: calendar != .notDetermined) {
                    events.requestFullAccessToEvents { _, _ in }
                }
                let bluetooth = CBManager.authorization
                row("Bluetooth", "Sees when headphones connect, and their battery.", anchor: "Privacy_Bluetooth",
                    allowed: bluetooth == .allowedAlways, asked: bluetooth != .notDetermined) {
                    self.bluetooth = CBCentralManager()
                }
                row("System Audio Recording", "Drives the visualizer from what's playing. Nothing is recorded.", anchor: "Privacy_AudioCapture",
                    allowed: heardSystemAudio ? true : nil, asked: askedSystemAudio) {
                    askedSystemAudio = true
                    // Hearing the output for a moment is what makes macOS ask.
                    tap.isRunning = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { tap.isRunning = false }
                }
                // Read only once asked: before that, opening a folder is what makes macOS ask.
                row("Desktop, Documents and Downloads", "Shows previews and details of the files you park on the shelf.",
                    anchor: "Privacy_FilesAndFolders", allowed: askedFolders && Self.folders.allSatisfy(Self.canOpen), asked: askedFolders) {
                    askedFolders = true
                    // macOS asks for each folder in turn, holding the thread that opens it until answered.
                    DispatchQueue.global(qos: .userInitiated).async { Self.folders.forEach { _ = Self.canOpen($0) } }
                }
            } header: {
                Text("Privacy")
            } footer: {
                Text("macOS doesn't tell apps whether System Audio Recording is allowed; it shows as allowed once the visualizer has heard something play.")
            }
        }
    }

    static let folders: [FileManager.SearchPathDirectory] = [.desktopDirectory, .documentDirectory, .downloadsDirectory]

    // Opening a protected folder asks macOS the first time, then answers at once.
    static func canOpen(_ folder: FileManager.SearchPathDirectory) -> Bool {
        guard let url = FileManager.default.urls(for: folder, in: .userDomainMask).first, let dir = opendir(url.path) else { return false }
        closedir(dir)
        return true
    }

    // `allowed` is nil where macOS gives no answer; such a row offers System Settings once asked.
    private func row(_ title: String, _ reason: String, anchor: String, allowed: Bool?, asked: Bool, ask: @escaping () -> Void) -> some View {
        LabeledContent {
            if allowed == true {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if asked {
                Button("Open System Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!)
                }
            } else {
                Button("Allow…", action: ask)
            }
        } label: {
            Text(title)
            Text(reason)
        }
    }
}

private struct AboutPane: View {
    let updater: SPUUpdater
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    private static let source = URL(string: "https://github.com/nyintosh/notchanc")!

    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                    Text("NotchANC").font(.title2.weight(.semibold))
                    Text("See at a glance when your AirPods are blocking out the world.").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            Section {
                LabeledContent("Version", value: "\(version) (\(build))")
                LabeledContent("Updates") {
                    Button("Check for Updates…") { updater.checkForUpdates() }
                }
                LabeledContent("Source code") {
                    Link("GitHub", destination: Self.source)
                }
                LabeledContent("License", value: "MIT")
            }
        }
    }
}
