# Changelog

## [1.0.13]
- **Out of the way in Mission Control.** The pill hides while Mission Control or App Exposé is open, and stays put when you switch desktops.
- **Opens when you mean it.** The card opens once the pointer rests on the pill, not whenever it passes over it.
- **Switch listening modes from the card.** Click the Noise Cancellation chip to pick Off, Transparency, Adaptive or Noise Cancellation.
- NotchANC can now ask for permission to control your browser, which clicking the track needs to switch to the tab that's playing.

## [1.0.12]
- **Clipboard history that lasts.** Your copies are now kept when NotchANC quits or updates, until you delete them, clear the history or turn it off.

## [1.0.11]
- **Files for the shelf.** The Permissions pane can now allow the Desktop, Documents and Downloads folders up front, so previews and details of the files you park on the shelf just work.
- System Audio Recording now shows as allowed in Permissions once the visualizer has heard something play.

## [1.0.10]
- **Drop files on the notch.** Drag files to the notch and the shelf opens, even when the pill is hidden. A quick shake still opens it anywhere.
- **Permissions in one place.** The first launch opens Settings on a new Permissions pane that shows what NotchANC may use, why, and lets you allow each in one go.
- **Liquid Glass.** On macOS 26 and later the open card sits on the system's glass, in a dark panel that stays readable over anything and keeps your state's colour.
- **New Settings.** A sidebar with an icon for each pane, a header on every pane, labelled rows, and a proper About page.
- **Clearer previews.** The shelf's and clipboard's preview shows the item larger, with its name and details under it. Files held over a full shelf get a drop box that fills the space.
- Settings and Quick Look now open in the middle of the display the pointer is on.
- Fixed the pill staying up, or showing and hiding over and over, with no headphones connected: it read old or other devices' AirPods lines from the system log.
- Fixed your Monochrome colour disappearing in Settings in light mode.

## [1.0.9]
- **Useful when nothing plays.** The idle pill shows how busy the Mac is: CPU and GPU on one side, memory and disk on the other, refreshed every 4 seconds.
- **Shake to open the shelf.** Dragging files past the menu bar no longer opens the shelf. Give them a quick shake while dragging and it opens on that screen, even if the pill was hidden. Files held over a shelf that already has some light up its drop box.
- **Monochrome.** A new colour that keeps the pill plain black, with no wash.
- The Noise Cancellation chip shows only while sound goes to headphones.
- Fixed the app's icon growing far too large when the card opened on the shelf or clipboard, or when switching back to the first tab.

## [1.0.8]
- **The card's tiles fill their row.** With a tile turned off in Settings › Card, or calendar access refused, the other tiles widen instead of leaving a blank space.

## [1.0.7]
- **A new look for the pill.** It is washed in its state's colour, shows the playing app's icon, and a pause mark while paused. Hovering opens one card: the listening mode (Noise Cancellation, Transparency, Adaptive) and the output device with its volume and your headphones' battery on top, the player below. On a display without a notch the bar now hugs its text.
- **Tiles in the card.** Under the player: the next calendar event with how soon it starts, and four rings for how busy the Mac is: processor, graphics, memory and disk. The calendar is read only after you press Show events.
- **File shelf.** Drag files onto the pill to park them; open one with a click, drag it back out to use it, search them by name, or Remove all. The files stay where they are. A pane beside them shows the chosen file's preview, kind, size and date.
- **Clipboard history.** The last fifty things you copied (text, rich text, images and files), in a tab of the card: your two newest copies on top, then the ones you pinned, then the rest, with a pane beside them previewing the chosen copy (the image, the text with its styling, a link's site). Click one to paste it where you're typing, or just copy it when no text field is active (macOS asks for Accessibility access once; switch pasting off in Settings › Card to only copy), paste styled text as plain text from ⌘K, search them, pin the ones to keep, delete one, or Clear all the rest. Kept in memory only except for pins, and anything a password manager marks as secret is skipped.
- **Keyboard shortcuts.** ⌥⇧C opens the clipboard and ⌥⇧F the shelf from any app, even while the pill is hidden. Type to search, ↑ and ↓ to choose, Return to paste or open, ⌘K for the other actions (paste as plain text, copy without pasting, open a link in the browser, pin, delete, clear all, show in Finder; type to find one, or use the shortcut shown beside each, such as ⌘↵ to copy without pasting or ⌃X to delete), Space for Quick Look on a file or a copy (with the search field empty; the arrows step through), Esc to close; a bar under the list shows both with their keys. Change or remove them in Settings › Card.
- **Quick timer and focus session.** Start a timer from the card (5, 15 or 25 minutes, or your own three lengths), or a focus session (25 or 50 minutes, set in Settings › Focus). The pill shows the time left, even while something plays (the sound then moves as a soft wave of light along its lower edge), and at the end chimes three times while the pill pulses and its bell rings, until you open the card, even over a full-screen app. A focus session can run one of your Shortcuts when it starts and another when it ends, to turn a macOS Focus on and off.
- **A new Settings window.** A sidebar with General, Pill, Card, Focus and About. Card turns each tile and the shelf and clipboard tabs on or off and sets their shortcuts; Focus sets the timer's three lengths and the focus session.
- **Out of the way in full screen.** While another app is full screen, the pill stays hidden until you push the pointer to the top of the screen, on every display.
- **Choose when the Now Playing pill shows.** Settings › Pill now offers Never, With headphones, With any output and Always. With any output also shows it for the Mac's speakers; Always keeps the pill in place even when nothing plays.

## [1.0.6]
- **Click the track to go to it.** Clicking the player's icon or title brings the playing app forward, and in a browser switches to the tab that's playing. macOS asks once per browser.
- **Control what's playing.** Hover the pill and it opens into a small player with the app's icon, title, artist, progress, and previous, play/pause and next. Play/pause changes the moment you press it.
- The collapsed pill's icons travel into the player, so opening and closing read as one smooth motion.
- **The visualizer moves with the music.** It follows the sound that's playing, so NotchANC now asks once for System Audio Recording. The sound stays on your Mac and is never recorded.
- Hovering waits a moment before opening, so passing over the menu bar doesn't open it.
- Now needs macOS 14.2 or later.

## [1.0.5]
- **Choose the menu bar icon** in Settings › General from ten options. While Noise Cancellation is on it shows your Noise Cancellation icon.
- Fixed a crash when turning **Hide menu bar icon** on or off, which also closed the Settings window.

## [1.0.4]
- **Customise each state.** Settings › Appearance now sets the colour and icon separately for Noise Cancellation and for Now Playing, with ten preset colours plus a picker for any colour. The menu bar icon follows the Noise Cancellation icon.
- The blue Now Playing pill can be turned off.
- Your previous accent colour carries over to Noise Cancellation.

## [1.0.3]
- **Now Playing without ANC.** When Noise Cancellation is off but something is playing through headphones (AirPods, any Bluetooth headset, or the headphone jack), the pill appears in blue with a music note list, "Now Playing" and the moving waveform. On displays without a notch it shows the current track directly. It hides two seconds after playback stops, so it doesn't flash between tracks.
- The Noise Cancellation pill and menu bar icon use a moon (quiet, like Do Not Disturb) instead of the AirPods glyph.
- **Right-click the pill** for the same menu as the menu bar icon: Settings, Check for Updates, Quit and the Noise Cancellation toggles. Handy with the menu bar icon hidden. Clicking the pill never takes focus from the app you're using.
- If Now Playing can't be read (for example on an older macOS), NotchANC retries less and less often instead of every few seconds.
- New README with screenshots, install steps and how it works. NotchANC is now MIT licensed.

## [1.0.2]
- Hovering opens the pill evenly on both sides: "Noise Cancellation On" on the left and the current track on the right, at the same width. Long titles scroll instead of widening the pill.
- On displays without a notch or Dynamic Island, the pill is back to its full scrolling "Noise Cancellation On" form; hovering swaps it for the current track.
- Titles in Myanmar, Thai and other tall scripts are no longer cut off at the bottom.

## [1.0.1]
- **Hover to see Now Playing.** The pill now stays compact: AirPods icon, notch, waveform. Hover it and the left side slides open to show the current track, or "Noise Cancellation On" when nothing is loaded.
- The waveform moves only while media is playing.
- **Settings window** with General, Appearance and About tabs. Choose ⌘, from the menu.
- **Hide menu bar icon.** Open NotchANC again to bring up Settings.
- Display choice, accent colour and Open at Login moved from the menu into Settings.

## [1.0.0]
- First signed and notarized release.
- **Show On**: pick which displays show the pill. New displays show it by default.
- The pill hugs the camera cutout on notch and Dynamic Island MacBooks, wherever the display sits in your arrangement.
- On displays without a cutout, the pill hides behind full-screen apps.
- Settings now survive relaunches: accent colour, Automatic and displays.
- Renamed AirPods are recognised.
- Automatic updates via **Check for Updates…**.
- New app icon.
