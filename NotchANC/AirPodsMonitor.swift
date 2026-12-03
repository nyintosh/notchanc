// macOS has no public API for the AirPods listening mode, but bluetoothd logs every change,
// e.g. "Listening Mode is set to 2" (1 Off, 2 Noise Cancellation, 3 Transparency, 4 Adaptive)
// and "... LsnM ANC ..." inside its device dumps. We read that log:
//   - on start / reconnect: `log show` for the last 30 minutes (current state)
//   - afterwards: a live `log stream`

import AppKit
import IOBluetooth

enum ListeningMode: Equatable {
    case off, noiseCancellation, transparency, adaptive
    case other   // a mode the log names in a way we don't know; only "not Noise Cancellation" is certain

    var label: String? {
        switch self {
        case .off: "Off"
        case .noiseCancellation: PillMode.anc.label
        case .transparency: "Transparency"
        case .adaptive: "Adaptive"
        case .other: nil
        }
    }

    // bluetoothd's numbers ("Listening Mode is set to 2") and words ("LsnM ANC", "as Transparency").
    init?(number: Int) {
        switch number {
        case 1: self = .off
        case 2: self = .noiseCancellation
        case 3: self = .transparency
        case 4: self = .adaptive
        default: return nil
        }
    }

    var number: UInt8? {
        switch self {
        case .off: 1
        case .noiseCancellation: 2
        case .transparency: 3
        case .adaptive: 4
        case .other: nil
        }
    }

    init(word: Substring) {
        switch word {
        case "ANC": self = .noiseCancellation
        case "Transparency": self = .transparency
        case "AutoANC", "Adaptive": self = .adaptive
        case "Off", "Normal": self = .off
        default: self = word.hasPrefix("NoiseC") ? .noiseCancellation : .other
        }
    }
}

final class AirPodsMonitor: NSObject {
    var onChange: ((ListeningMode?) -> Void)?   // nil once the headphones are gone
    var onStatus: ((String) -> Void)?
    private var proc: Process?
    private var buffer = Data()
    private var timer: Timer?
    private var running = false
    private var wasConnected: Bool?
    var isConnected: () -> Bool = AirPodsMonitor.headphonesConnected

    private let predicate = "process == \"bluetoothd\" AND (eventMessage CONTAINS \"LsnM\" OR eventMessage CONTAINS \"Listening Mode is set to\" OR eventMessage CONTAINS \"Received Listen mode\")"

    func start() {
        stop()
        running = true
        backfill()
        stream()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.checkConnection() }
    }

    func stop() {
        running = false
        timer?.invalidate(); timer = nil
        proc?.terminationHandler = nil
        proc?.terminate(); proc = nil
        buffer.removeAll()
        wasConnected = nil
    }

    // The mode a log line reports; nil = line not understood
    static func parse(_ line: String) -> ListeningMode? {
        if let r = line.range(of: "Listening Mode is set to ") {
            let digits = line[r.upperBound...].prefix(while: { $0.isNumber })
            if let n = Int(digits) { return ListeningMode(number: n) ?? .other }
        }
        if let r = line.range(of: "Received Listen mode"), let asR = line.range(of: " as ", range: r.upperBound..<line.endIndex) {
            return ListeningMode(word: line[asR.upperBound...].prefix(while: { $0.isLetter }))
        }
        if let r = line.range(of: "LsnM ") {
            let word = line[r.upperBound...].prefix(while: { $0.isLetter })
            if word.isEmpty { return nil }
            return ListeningMode(word: word)
        }
        return nil
    }

    private func backfill() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
            p.arguments = ["show", "--last", "30m", "--style", "compact", "--predicate", self.predicate]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = Pipe()
            guard (try? p.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            var state: ListeningMode?
            for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
                if let v = Self.parse(String(line)) { state = v }
            }
            if let state {
                DispatchQueue.main.async { if self.running { self.report(state) } }
            }
        }
    }

    private func stream() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["stream", "--style", "compact", "--predicate", predicate]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.consume(d) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.running else { return }
                self.onStatus?("AirPods: log stream stopped, retrying…")
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if self.running { self.stream() } }
            }
        }
        do {
            try p.run()
            proc = p
            onStatus?("AirPods: watching ✓")
        } catch {
            onStatus?("AirPods: can't read system log")
        }
    }

    private func consume(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let lineData = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let v = Self.parse(String(decoding: lineData, as: UTF8.self)) { report(v) }
        }
    }

    // A mode counts only while headphones are connected: the log also holds old lines, and lines about AirPods
    // that belong to another device nearby, which would otherwise turn the pill on, or on and off.
    func report(_ mode: ListeningMode) {
        guard isConnected() else { return }
        onChange?(mode)
    }

    // Matched by device class, not name, so renamed AirPods still count. No list (Bluetooth access refused, or
    // nothing paired) means no headphones this app can see.
    static func headphonesConnected() -> Bool {
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return devices.contains { $0.isConnected() && $0.deviceClassMajor == kBluetoothDeviceClassMajorAudio }
    }

    // The listening chip's menu, at the pointer: the modes in the order the system lists them, the current one ticked.
    static func showMenu(current: ListeningMode?) {
        let menu = NSMenu()
        for mode in [ListeningMode.off, .transparency, .adaptive, .noiseCancellation] {
            let item = NSMenuItem(title: mode.label ?? "", action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.number
            item.state = mode == current ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    // The new mode reaches the chip the usual way, through bluetoothd's log.
    // ponytail: IOBluetooth's private setter, numbered as bluetoothd logs the modes; no public API switches them.
    // If Apple removes it, picking a mode does nothing.
    @objc private static func pick(_ item: NSMenuItem) {
        let selector = Selector(("setListeningMode:"))
        guard let number = item.representedObject as? UInt8,
              let method = class_getInstanceMethod(IOBluetoothDevice.self, selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, UInt8) -> Void
        let set = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        for device in devices where device.isConnected() && device.deviceClassMajor == kBluetoothDeviceClassMajorAudio {
            set(device, selector, number)
        }
    }

    // Hide the indicator when the headphones disconnect; re-read the state when they come back.
    private func checkConnection() {
        let connected = isConnected()
        if connected != wasConnected {
            if connected { backfill() } else { onChange?(nil); onStatus?("AirPods: not connected") }
            wasConnected = connected
        }
    }
}
