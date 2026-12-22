# SergeoWidget

A calendar and countdown panel for the macOS desktop, or a small drop on the left edge of the screen that flows out into the panel.

![The panel](docs/panel.png)

![Side bar: the thin strip and the opened panel](docs/sidebar.png)

![The drop flowing open](docs/drop.png)

![Countdowns](docs/countdowns.png)

*Screenshots use demo data.*

## Features

- Today's and coming events from the Calendar app, with a bar showing how far the day has gone. Choose which calendars are shown.
- A month view, or a single date line in one of several fonts and languages.
- New events from the **+** button, with an alert.
- Any number of countdowns. The nearest one is in its own square; a pop-up appears when one reaches zero.
- Pop-ups for Calendar alerts.
- Battery level of the Mac and of connected accessories.
- Three looks (right-click → *Look*):
  - *Desktop widget*: sits on the desktop, drag it where you like.
  - *Side bar*: a narrow strip on the left edge with today's events; opens on hover.
  - *Side bar compact*: only a drop in the middle of the left edge. It swells when the pointer comes near, flows out into the panel, and turns into the notification when there is one.

## Build and install

Needs macOS 14 or later and the Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/SergeoKuznec/SergeoWidget.git
cd SergeoWidget
./build.sh install
```

The app goes to `~/Applications`. Allow calendar access when it asks. *Launch at login* is in the right-click menu.

Without an "Apple Development" certificate the build is signed ad hoc, and macOS may ask for calendar access again after each rebuild.

The battery levels of accessories come from a private macOS function, so they may stop working in a future macOS.

## Privacy

Everything stays on your Mac: the app makes no network connections. Countdowns and settings are kept in the app's preferences.

## License

MIT, see [LICENSE](LICENSE). The bundled fonts have their own licenses in [Fonts/licenses](Fonts/licenses).
