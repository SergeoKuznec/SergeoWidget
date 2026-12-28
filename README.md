# SergeoWidget

A calendar and countdown panel for the macOS desktop, or a small drop on the left edge of the screen that flows out into the panel.

![The panel](docs/panel.png)

![Side bar: the thin strip and the opened panel](docs/sidebar.png)

![The drop flowing open](docs/drop.png)

![Countdowns](docs/countdowns.png)

*Screenshots use demo data.*

## Features

- Today's and coming events from the Calendar app, with a bar showing how far the day has gone. Choose which calendars are shown.
- A month view, or a single date line: the font and the language are chosen separately.
- New events from the **+** button, in a calendar picked by account, with up to six alerts. With a place typed, one of them can be *Time to leave*: the drive from where you are (Apple Maps, needs location access) plus 5 minutes.
- Any number of countdowns. The nearest one is in its own square; a pop-up appears when one reaches zero.
- Hold the three dots at the right of an event for a second and a half to edit or delete it.
- Pop-ups for Calendar alerts.
- Opacity slider in *Settings → Colours*, remembered for each colour.
- Panel colour (right-click → *Panel colour*): Glass (the default, the same as the SergeoStat bar), the standard dark blue, black, graphite, navy, blue, green, burgundy, purple, and two more glasses.
- Settings window (the gear next to **+**, or right-click → *Settings…*): all options with square switches; it stays open while you change them.
- File shelf above the batteries: drop files on it, open the destination, drag the header or the box to move or copy them all there (*Copy* / *Move*). Programs that can only copy (browsers, chats, mail) get a copy even in *Move*, and the files stay on the shelf. In the drop look, dragging files to the drop brings out just the shelf, without the panel; close it with the cross. With files on it, *Mail* and *AirDrop* send them at once. Switch it off in *Settings → View*.
- Application row: five places above the file shelf, ten with the second row, which appears with the sixth program, and fifteen with the third, which appears as soon as two rows are full. Click **+** to choose a program, click its icon to open it. Reorder, add and remove them in *Settings → Apps*, where the icons also come in three sizes.
- Battery level of the Mac and of connected accessories.
- The pin under **+** keeps the side panel open until you click it again.
- Three looks (right-click → *Look*):
  - *Desktop widget*: sits on the desktop, drag it where you like.
  - *Side bar*: a narrow strip on the left edge with today's events; opens on hover.
  - *Side bar compact* (how a fresh install starts): only a drop in the middle of the left edge. It swells when the pointer comes near and leans after it up and down like water (press at the very edge and drag it to another height), flows out into the panel, and turns into the notification when there is one. *Closed shape* turns the drop into a *Brow*, a thin flat tab like the SergeoStat bar. *Panel width* offers a normal and a wide panel for both, and *Hide after* sets how soon the panel goes away once the pointer leaves: at once, or after 0.5, 1 or 2 seconds.

## Build and install

Needs macOS 14 or later and the Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/SergeoKuznec/SergeoWidget.git
cd SergeoWidget
./build.sh install
```

The app goes to `~/Applications`. Allow calendar access when it asks. *Launch at login* is in the right-click menu.

Without a code signing certificate named *SergeoWidget Release* the build is signed ad hoc, and macOS may ask for calendar access again after each rebuild or update.

The battery levels of accessories come from a private macOS function, so they may stop working in a future macOS.

## Updates

Right-click → *Check for updates*. A new version is installed only after you click *Update*, and only if it carries the project's signature.

To publish a release: raise the version in `Info.plist`, run `./release.sh`, and attach `SergeoWidget-X.Y.zip` and its `.sig` from `releases/` to a GitHub release tagged `vX.Y`. The signing key stays in the maintainer's keychain (`swift tools/release-sign.swift keygen` creates it once; its public half goes into `Sources/Updater.swift`).

## Privacy

Your events, countdowns and settings stay on your Mac. The only network connection is the update check: shortly after launch and every six hours the app asks GitHub for the latest release (right-click → *Check for updates automatically* turns it off).

## License

MIT, see [LICENSE](LICENSE). The bundled fonts have their own licenses in [Fonts/licenses](Fonts/licenses).
