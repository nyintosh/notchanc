// The last things copied, for the card's clipboard tab: text, rich text, images and files. Saved to disk, so they
// outlive a quit; the ones the user pins are saved apart, get a section of their own and outlive Clear all.
// Anything a password manager marks as secret or passing is never kept.

import AppKit
import ImageIO

// One copy: each pasteboard item it had, in each of the common formats it came in, so pasting it back offers the
// app the same choice of plain text, rich text, image or file.
struct Copy: Identifiable, Codable {
    let id: UUID
    let items: [[String: Data]]   // per item, its formats by pasteboard type
    let picture: Picture?         // for an image, its thumbnail and size
    let text: String              // its plain text, for Paste as plain text
    let files: [URL]
    let title: String             // what the row shows and the search looks in: file names, the text, or the image's size

    struct Picture {
        let thumbnail: NSImage
        let width: Int
        let height: Int
    }

    private enum CodingKeys: CodingKey { case id, items }

    init(items: [[String: Data]], id: UUID = UUID()) {
        self.id = id
        self.items = items
        let picture = Self.imageData(in: items).flatMap(Self.picture)
        // A copy with no plain text of its own (rich text only) reads its rich text's words.
        let text = items.first?[NSPasteboard.PasteboardType.string.rawValue].flatMap { String(data: $0, encoding: .utf8) }
            ?? items.first?[NSPasteboard.PasteboardType.rtf.rawValue].flatMap { NSAttributedString(rtf: $0, documentAttributes: nil)?.string }
            ?? ""
        let files = items.compactMap { $0[NSPasteboard.PasteboardType.fileURL.rawValue].flatMap { URL(dataRepresentation: $0, relativeTo: nil) } }
        self.picture = picture
        self.text = text
        self.files = files
        if !files.isEmpty {
            title = files.map(\.lastPathComponent).joined(separator: ", ")
        } else if let picture, text.isEmpty {
            title = "Image \(picture.width) × \(picture.height)"
        } else {
            title = text
        }
    }

    init(text: String) { self.init(items: [[NSPasteboard.PasteboardType.string.rawValue: Data(text.utf8)]]) }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(items: try c.decode([[String: Data]].self, forKey: .items), id: try c.decode(UUID.self, forKey: .id))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(items, forKey: .items)
    }

    // Styled text: rich text or a web page's markup beside the plain text, which Paste as plain text drops.
    var isRich: Bool {
        !text.isEmpty && items.contains { item in
            [NSPasteboard.PasteboardType.rtf, .rtfd, .html].contains { item[$0.rawValue] != nil }
        }
    }

    var bytes: Int { items.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.count } } }

    // Decoded once, small: the full image is never held as a bitmap.
    private static func picture(_ data: Data) -> Picture? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = thumbnail(data, longestSide: 64),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return Picture(thumbnail: image, width: width, height: height)
    }

    // An image no larger than it's shown: the row's mark, or the preview beside the list.
    static func thumbnail(_ data: Data, longestSide: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                          kCGImageSourceThumbnailMaxPixelSize: longestSide] as CFDictionary)
        else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }

    // The image a copy holds, if any: its first item's PNG or TIFF.
    var imageData: Data? { Self.imageData(in: items) }

    private static func imageData(in items: [[String: Data]]) -> Data? {
        items.first.flatMap { $0[NSPasteboard.PasteboardType.png.rawValue] ?? $0[NSPasteboard.PasteboardType.tiff.rawValue] }
    }
}

final class Clipboard: ObservableObject {
    static let limit = 50
    static let pasteKey = "clipboardPaste"
    // ponytail: a copy bigger than this (a huge image) isn't kept, so fifty of them can't fill the memory.
    static let maxBytes = 32 << 20
    // The formats kept. Asking for every format an app offers can make it render ones nobody uses (a spreadsheet
    // drawing its cells as a PDF), so only the common ones are taken; an app's private formats are not.
    static let formats: [NSPasteboard.PasteboardType] = [.string, .rtf, .rtfd, .html, .png, .tiff, .pdf, .fileURL, .URL]
    // The markers apps agreed on at nspasteboard.org for contents that must not be recorded.
    private static let secret: Set<NSPasteboard.PasteboardType> = [
        .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType"), .init("org.nspasteboard.AutoGeneratedType"),
    ]
    private static let pinnedFile = URL.applicationSupportDirectory.appending(path: "NotchANC/Pinned.plist")
    // One file per copy, so a new copy writes one file rather than all fifty, some of which can be large images.
    private static let historyFolder = URL.applicationSupportDirectory.appending(path: "NotchANC/History")
    private let saving = DispatchQueue(label: "NotchANC.Clipboard", qos: .utility)

    // The unpinned history, newest first.
    @Published private(set) var items = Clipboard.loadHistory(from: historyFolder) {
        didSet {
            let (old, new) = (oldValue, items)
            saving.async { Self.saveHistory(new, replacing: old, in: Self.historyFolder) }
        }
    }
    @Published private(set) var pinned = (try? Data(contentsOf: pinnedFile)).flatMap { try? PropertyListDecoder().decode([Copy].self, from: $0) } ?? []

    // What the tab lists: the recent ones first.
    var all: [Copy] { items + pinned }
    private let board = NSPasteboard.general
    private var count = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var askedForAccess = false

    // ponytail: the pasteboard sends no change notice, so its counter is polled twice a second.
    func start() {
        Self.clearPreviews()   // left over if the app quit while Quick Look was open
        timer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.check() }
    }

    // Turned off in Settings, it forgets what it had and takes nothing in.
    private func check() {
        // An app clears the pasteboard and then writes to it; caught in between, it's looked at again next time.
        guard board.changeCount != count, board.types?.isEmpty == false else { return }
        count = board.changeCount
        guard UserDefaults.standard.bool(forKey: CardPart.clipboard.rawValue) else {
            if !items.isEmpty { items = [] }
            return
        }
        guard let types = board.types, Self.secret.isDisjoint(with: types), let found = board.pasteboardItems else { return }
        let copy = Copy(items: found.map { item in
            Dictionary(uniqueKeysWithValues: Self.formats.filter(item.types.contains).compactMap { type in
                item.data(forType: type).map { (type.rawValue, $0) }
            })
        }.filter { !$0.isEmpty })
        guard copy.bytes <= Self.maxBytes, !pinned.contains(where: { $0.items == copy.items }) else { return }
        items = Self.adding(copy, to: items)
    }

    // Forgets the history but not the pins; whatever is on the pasteboard itself stays there.
    func clear() { items = [] }

    // Takes one copy out, pinned or not.
    func remove(_ copy: Copy) {
        items.removeAll { $0.id == copy.id }
        guard isPinned(copy) else { return }
        pinned.removeAll { $0.id == copy.id }
        savePins()
    }

    func togglePin(_ copy: Copy) {
        (pinned, items) = Self.togglingPin(copy, pinned: pinned, items: items)
        savePins()
    }

    func isPinned(_ copy: Copy) -> Bool { pinned.contains { $0.id == copy.id } }

    private func savePins() {
        do {
            try FileManager.default.createDirectory(at: Self.pinnedFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try PropertyListEncoder().encode(pinned).write(to: Self.pinnedFile, options: .atomic)
        } catch {
            NSLog("NotchANC: couldn't save the pinned copies: \(error)")
        }
    }

    // Writes the copies that joined the history and deletes the ones that left. A copy always joins at the top, so
    // the newest file is the top copy and no separate order is kept.
    static func saveHistory(_ items: [Copy], replacing old: [Copy], in folder: URL) {
        let ids = Set(items.map(\.id)), oldIDs = Set(old.map(\.id))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for copy in old where !ids.contains(copy.id) {
                try? FileManager.default.removeItem(at: historyFile(of: copy.id, in: folder))
            }
            for copy in items.reversed() where !oldIDs.contains(copy.id) {
                try PropertyListEncoder().encode(copy).write(to: historyFile(of: copy.id, in: folder), options: .atomic)
            }
        } catch {
            NSLog("NotchANC: couldn't save the clipboard history: \(error)")
        }
    }

    static func loadHistory(from folder: URL) -> [Copy] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let created = { (file: URL) in (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        return files.filter { $0.pathExtension == "plist" }.sorted { created($0) > created($1) }.prefix(limit).compactMap { file in
            (try? Data(contentsOf: file)).flatMap { try? PropertyListDecoder().decode(Copy.self, from: $0) }
        }
    }

    private static func historyFile(of id: UUID, in folder: URL) -> URL { folder.appending(path: "\(id.uuidString).plist") }

    // Pinning moves a copy to the end of the pins; unpinning puts it back at the top of the history.
    static func togglingPin(_ copy: Copy, pinned: [Copy], items: [Copy]) -> (pinned: [Copy], items: [Copy]) {
        pinned.contains { $0.id == copy.id }
            ? (pinned.filter { $0.id != copy.id }, adding(copy, to: items))
            : (pinned + [copy], items.filter { $0.id != copy.id })
    }

    // Puts a copy back on the pasteboard, in all its formats or as plain text only. The next check moves the full
    // copy to the top; a plain one isn't recorded, since it's already listed.
    func copy(_ copy: Copy, plain: Bool) {
        board.clearContents()
        if plain {
            board.setString(copy.text, forType: .string)
            count = board.changeCount
            return
        }
        board.writeObjects(copy.items.map { formats in
            let item = NSPasteboardItem()
            formats.forEach { item.setData($1, forType: .init($0)) }
            return item
        })
    }

    // Presses ⌘V for the user, so what was just put on the pasteboard lands in the app in front, if it has a place
    // to type. macOS lets an app press keys only with Accessibility access; without it the copy stays on the
    // pasteboard and macOS is asked, once a launch, to offer the access.
    // ponytail: key code 9 is V on the layouts that keep ⌘V there; look the key up by layout if one that moves it matters.
    func paste() {
        guard UserDefaults.standard.bool(forKey: Self.pasteKey) else { return }
        guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): !askedForAccess] as CFDictionary) else {
            askedForAccess = true
            return
        }
        guard Self.focusTakesText() else { return }
        for down in [true, false] {
            let key = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: down)
            key?.flags = .maskCommand
            key?.post(tap: .cghidEventTap)
        }
    }

    // Whether the focused element in the app in front takes text. With nothing focused (a Finder window, a page
    // with no field active) the copy is left on the pasteboard: ⌘V there could paste files into a folder. An app
    // that doesn't answer (some terminals) is taken to take text, as typing there works.
    static func focusTakesText() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.5)   // a hung app mustn't hold up the pill
        var focused: CFTypeRef?
        switch AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) {
        case .success: break
        case .noValue: return false
        default: return true
        }
        guard let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return true }
        let element = focused as! AXUIElement
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue { return true }
        var range: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success
    }

    // Quick Look shows files, so a copy is written to one while it's being previewed, in the format that shows it
    // best; the folder is emptied when Quick Look closes. A copied file is shown as itself.
    private static let previews = FileManager.default.temporaryDirectory.appending(path: "NotchANC Previews")

    static func previewFile(for copy: Copy) -> URL? {
        if let file = copy.files.first { return file }
        guard let (type, ext) = previewFormat(of: copy), let data = copy.items.first?[type] else { return nil }
        // Named after the copy, as Quick Look's title shows it; a folder per copy keeps equal names apart.
        let folder = previews.appending(path: copy.id.uuidString)
        let file = folder.appending(path: "\(previewName(of: copy)).\(ext)")
        guard !FileManager.default.fileExists(atPath: file.path) else { return file }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file)
            return file
        } catch {
            NSLog("NotchANC: couldn't write a preview: \(error)")
            return nil
        }
    }

    static func clearPreviews() { try? FileManager.default.removeItem(at: previews) }

    // A file name from the copy's first line: at most 60 characters, no slashes or colons, never empty.
    static func previewName(of copy: Copy) -> String {
        let line = copy.title.split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) }.map(String.init) ?? ""
        let name = String(line.trimmingCharacters(in: .whitespaces).prefix(60))
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return name.isEmpty ? "Copy" : name
    }

    // The richest format a copy has that Quick Look can show, as its pasteboard type and a file extension.
    static func previewFormat(of copy: Copy) -> (type: String, ext: String)? {
        let formats: [(NSPasteboard.PasteboardType, String)] = [(.png, "png"), (.tiff, "tiff"), (.pdf, "pdf"), (.rtf, "rtf"),
                                                                 (.html, "html"), (.string, "txt")]
        return formats.first { copy.items.first?[$0.0.rawValue] != nil }.map { ($0.0.rawValue, $0.1) }
    }

    enum Kind: Equatable {
        case link, color(NSColor), text, rich, image(NSImage), files
    }

    // What a copy is, for the mark beside it.
    static func kind(of copy: Copy) -> Kind {
        if !copy.files.isEmpty { return .files }
        if let picture = copy.picture, copy.text.isEmpty { return .image(picture.thumbnail) }
        if copy.isRich { return .rich }
        return kind(of: copy.text)
    }

    // What a text is: a web link, a "#RRGGBB" colour, or text.
    static func kind(of text: String) -> Kind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let color = NSColor(hex: trimmed) { return .color(color) }
        if !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed), let scheme = url.scheme,
           ["http", "https"].contains(scheme.lowercased()), url.host != nil { return .link }
        return .text
    }

    // Newest first, each copy once, blank ones ignored, the oldest dropped past the limit.
    static func adding(_ copy: Copy, to items: [Copy]) -> [Copy] {
        guard !copy.title.allSatisfy(\.isWhitespace) else { return items }
        return Array(([copy] + items.filter { $0.items != copy.items }).prefix(limit))
    }
}
