<p align="center">
  <img src="docs/images/icon.png" width="128" alt="NotchANC icon">
</p>

<h1 align="center">NotchANC</h1>

<p align="center">
  See at a glance when your AirPods are blocking out the world.<br>
  A small pill around your MacBook's notch or Dynamic Island, with what's playing and a card of things worth a glance.
</p>

<p align="center">
  <a href="https://github.com/nyintosh/notchanc/releases/latest"><b>Download the latest release</b></a>
  · macOS 14.2 or later · Free and open source
</p>

---

## What it does

When your AirPods switch to **Noise Cancellation**, a black pill appears around the notch, washed in the colour you chose, with a moon icon or the playing app's icon. When they switch back to Transparency or Off, it fades away.

<p align="center">
  <img src="docs/images/notch-collapsed.png" width="324" alt="The collapsed pill beside the notch: the playing app's icon on the left, the visualizer on the right">
</p>

Hover it and it opens into one card. On top, the listening mode and where sound is going. Then the player: the playing app's icon, the title and artist, a progress bar, and previous, play/pause and next. Under it, tiles worth a glance: your next event, how busy the Mac is, a quick timer. Tabs on the right switch to a shelf for files and to your recent copies. The pill's icons travel into the card, so the two read as one piece.

<p align="center">
  <img src="docs/images/notch-hover.png" width="671" alt="The hovered pill: Noise Cancellation on, the AirPods with their volume and battery, and three tabs; the player showing Midnight Drive; the next-event tile, four rings for the Mac and a timer tile">
</p>

On displays without a notch, such as an external monitor, the pill sits centred in the menu bar with the track's name, as wide as it needs. Hovering opens the same card.

<p align="center">
  <img src="docs/images/display-anc.png" width="271" alt="Pill on an external display showing Midnight Drive — The Stand-Ins">
  <br>
  <img src="docs/images/display-hover.png" width="670" alt="The same pill while hovered: the card with status, tabs, player and tiles">
</p>

### Features

- **Automatic.** NotchANC follows your AirPods' listening mode with no setup and nothing to pair. The card names the mode you're in: Noise Cancellation, Transparency or Adaptive.
- **Now Playing.** Shows the track from any app: music, videos in a browser, podcasts. Hover to open the card and pause, skip or go back. Click the track to jump to the app, or the browser tab, that's playing it.
- **Status at a glance.** The top of the card shows the listening mode, where sound is going and its volume, and your headphones' battery.
- **Tiles.** Under the player: your next calendar event, four rings for how busy the Mac is (processor, graphics, memory, disk), and a timer.
- **Quick timer and focus session.** Start a timer in one click; the pill counts down, and at the end it chimes and pulses until you open the card. A focus session can also run Shortcuts of yours when it starts and ends, to switch a macOS Focus.
- **File shelf.** Drag files to the notch, or give them a quick shake anywhere, and the shelf opens; drop them on it to park them, then drag one back out when you need it. The files stay where they are. A pane beside them previews the one you choose or point at.
- **Clipboard history.** The last fifty things you copied: text, rich text, images and files. Your two newest copies sit on top, then the ones you pinned, then the rest; a pane beside the list previews the one you choose or point at. Click one to paste it where you're typing (with no text field active it's only copied; or turn pasting off), paste styled text as plain text, pin the ones to keep, delete one, or clear the rest.
- **Search and shortcuts.** The shelf and the clipboard are searchable. ⌥⇧C and ⌥⇧F open them from any app, keyboard only: type to search, ↑ and ↓ to choose, Return to paste or open (Return alone takes your latest copy), ⌘K for the other actions (paste as plain text, copy without pasting, open a link in the browser, pin, delete, clear all, show in Finder; type to find one, or use the shortcut shown beside each, such as ⌘↵ to copy without pasting or ⌃X to delete), Space for Quick Look on a file or a copy (with the search field empty; the arrows step through), Esc to close. A bar under the list shows the main action and Actions with their keys, and works with the mouse too.
- **A live visualizer.** The bars beside the notch move with the sound that's playing. While a timer shows its countdown there, the sound becomes a soft wave of light along the pill's lower edge.
- **Media without ANC.** With Noise Cancellation off, the pill takes the Now Playing colour and shows the playing app's icon while audio plays through headphones (AirPods, any Bluetooth headset, or the headphone jack). In Settings › Pill, choose instead to show it for sound from any output, to keep it always visible, or to never show it.
- **Notch, Dynamic Island or neither.** Sizes itself to the camera cutout on notch MacBooks and on the MacBook Pro with Dynamic Island. Choose which displays show it.
- **Stays out of the way.** Clicks pass through to the menu bar. While another app is full screen it stays out of sight until you push the pointer to the top of the screen, like the menu bar, and it hides while Mission Control or App Exposé is open. Clicking it never brings NotchANC to the front; only its search field takes the keyboard, and gives it back when the card closes.
- **Right-click the pill** for Settings, Check for Updates and Quit.
- **Hide the menu bar icon** if you prefer. Open NotchANC again to bring up Settings.
- **Make it yours.** Pick the colour (any colour, or Monochrome for a plain black pill) and icon for each state, choose the menu bar icon, choose when the Now Playing pill shows, turn each tile and tab of the card on or off, change the keyboard shortcuts, set the timer's lengths, open at login, and get automatic updates.

<p align="center">
  <img src="docs/images/settings-general.png" width="400" alt="Settings, General pane">
  <img src="docs/images/settings-pill.png" width="400" alt="Settings, Pill pane: colour and icon for each state, and when Now Playing shows">
</p>

## Install

1. Download `NotchANC-x.y.z.dmg` from [Releases](https://github.com/nyintosh/notchanc/releases/latest).
2. Open it and drag **NotchANC** into **Applications**.
3. Launch it. A pair of AirPods appears in your menu bar, and Settings opens on **Permissions**, where you can allow each of these in one go (or later, from the same pane):
   - **Accessibility**, so NotchANC can paste the copy you pick from the clipboard history. It uses the access only to press ⌘V; without it, the copy is still on the clipboard. Turn pasting off in Settings › Card.
   - **Calendar**, to show your next event in the card. NotchANC only reads it. The tile's **Show events** button asks too.
   - **Bluetooth**, to notice when your headphones connect and disconnect, and read their battery.
   - **System Audio Recording**, only to move the visualizer while something plays. The sound stays on your Mac and is never recorded.
   - **Desktop, Documents and Downloads**, to show previews and details of the files you park on the shelf.
4. The first time you click a track playing in a browser, allow NotchANC to control that browser. It only switches to the playing tab.

The app is signed with a Developer ID and notarized by Apple, so it opens without Gatekeeper warnings. It checks GitHub for updates and installs them from **Check for Updates…**.

## How it works

macOS has no public API for any of this, so NotchANC combines what the system already exposes.

| Question | Where the answer comes from |
|---|---|
| Is Noise Cancellation on? | The Bluetooth daemon logs every listening-mode change, for example `LsnM ANC`. NotchANC reads it with Apple's `log` tool: the last 30 minutes at launch, then a live stream. |
| What's playing? | macOS 15.4 and later only let Apple's own processes read Now Playing. NotchANC asks Apple's `osascript` to read it once a second and report only changes, and to send play/pause, next and previous. Clicking the track asks the browser over AppleScript for the tab whose title holds it. |
| How loud is it? | A Core Audio process tap hears the Mac's output while the pill shows something playing. NotchANC splits it into five frequency bands for the bars and keeps nothing. |
| Where is sound going? | Core Audio reports the current output's name and volume, whether it is Bluetooth or the headphone jack, and notifies when any of that changes. |
| How charged are the headphones? | No API gives AirPods battery levels, so NotchANC reads them from the Bluetooth section of Apple's `system_profiler` report while the card is open. |
| How busy is the Mac? | The kernel reports processor and memory use and the startup disk reports its space. Graphics use comes from the figures the graphics driver publishes in the I/O Registry. |
| What's next on the calendar? | EventKit, for the next timed event in the coming day, once you have allowed it. |
| What was copied? | The pasteboard has no change notice, so NotchANC checks its counter twice a second and keeps the last fifty copies, in their common formats (plain and rich text, web markup, images, PDF, files and links). Picking one puts it back on the pasteboard and presses ⌘V for you. |
| Where's the notch or island? | `NSScreen` reports the camera cutout as a top safe-area inset plus the free areas to its left and right. The pill hugs whatever gap they leave, so it fits notches and the Dynamic Island alike. |

The pill is a borderless, non-activating window at menu bar level. It ignores the mouse unless the pointer is on it, so you can still use the menu bar underneath.

These sources are undocumented and may change with a macOS update. If one stops working, NotchANC keeps running and simply shows less.

## Privacy

- Everything stays on your Mac. NotchANC has no analytics, no accounts and no servers.
- Its only network traffic is the update check, which fetches [`appcast.xml`](appcast.xml) from this repository.
- From the system it reads the Bluetooth daemon's listening-mode lines in the log, the title and artist of what's playing, your headphones' battery level, how busy the Mac is, and, only if you allow it, your next calendar event.
- The clipboard history holds the last fifty things you copied, saved in NotchANC's Application Support folder so it outlives a quit, until you delete a copy, clear the history or turn it off (a copy you open in Quick Look is written to a temporary file that is deleted when Quick Look closes); anything a password manager marks as secret is never kept. A copy you pin is saved there too until you unpin it, and Clear all leaves it. For a copied file, only its location is kept, not its contents. Turn the history off in Settings › Card.
- The shelf remembers the paths of the files you dropped on it, nothing of their contents.
- A focus session runs a Shortcut only if you picked one in Settings › Focus.
- It stores nothing but your settings, the shelf's paths, the clipboard history and the copies you pinned.

## Scripting

Other tools can turn the pill on or off with a distributed notification:

```swift
DistributedNotificationCenter.default().postNotificationName(.init("notchanc.set"), object: "on", deliverImmediately: true)
```

While **Automatic** is on, the next AirPods mode change overrides the manual state.

## Building from source

Requires Xcode 27. The only dependency is [Sparkle](https://sparkle-project.org), fetched by Swift Package Manager.

```sh
git clone https://github.com/nyintosh/notchanc.git
cd notchanc
xcodebuild -scheme NotchANC -derivedDataPath build/test test   # unit tests
open NotchANC.xcodeproj                                          # or build and run in Xcode
```

| Path | What's in it |
|---|---|
| `NotchANC/App.swift` | Menu bar item, menu, and the logic that decides when the pill shows |
| `NotchANC/Overlay.swift` | Pill layout (unit-tested), the pill and its card, hover and animation |
| `NotchANC/AirPodsMonitor.swift` | Reads the listening mode from the system log |
| `NotchANC/NowPlaying.swift` | Reads Now Playing through `osascript` |
| `NotchANC/AudioOutput.swift` | Watches where sound goes: the device, its volume, headphones or not |
| `NotchANC/AudioTap.swift` | Hears the Mac's output for the visualizer |
| `NotchANC/Glance.swift` | Reads headphone battery, the next event and how busy the Mac is |
| `NotchANC/Countdown.swift` | The quick timer and the focus session |
| `NotchANC/Shelf.swift` | Files parked on the pill |
| `NotchANC/Clipboard.swift` | The recent and pinned copies |
| `NotchANC/Hotkeys.swift` | The global keyboard shortcuts |
| `NotchANC/Settings.swift` | The Settings window |
| `tools/icon.swift` | Draws the app icon |
| `tools/release.sh` | Builds, signs, notarizes and publishes a release |

`tools/release.sh` needs the maintainer's Developer ID certificate, App Store Connect API key (`ASC_KEY` path, `ASC_ID`, `ASC_ISSUER` in the environment) and Sparkle signing key, so forks should change the team, feed URL and keys first. [docs/development.md](docs/development.md) explains how the parts fit.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE) © 2026 Nyi Nyi Htun
