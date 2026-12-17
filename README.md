**English** · [Русский](README.ru.md)

# Caffeine

A small macOS menu bar app that keeps your Mac awake. Click the cup: a full cup means the Mac stays awake, an empty cup means it sleeps as usual. No Dock icon.

Requires **macOS 27 or later** on **Apple Silicon**.

## Installation

- **Download from Releases** — open the [Releases](../../releases/latest) page and download `Caffeine-<version>.zip`.
- **Build it yourself** — see [Building from source](#building-from-source).

Move `Caffeine.app` to `/Applications` and open it.

An ad-hoc signed app downloaded from the internet is blocked by Gatekeeper on first launch. Either allow it in System Settings → Privacy & Security → Open Anyway, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Caffeine.app
```

## Using it

**Click** the cup to turn Caffeine on (indefinitely) or off. **Right-click** (or Control-click) it for the menu:

- **Activate for** — a slider: 30 minutes, 1, 2, 4, 8 or 12 hours, or indefinitely
- **Activate until** — a slider for a clock time, every 15 minutes over the next 12 hours

  A slider only chooses and shows the choice in the item above it. Click that item (**Activate for 4 hours**, **Activate until 16:00**) to start. A click on the cup is always indefinitely.

  Once the cup is on, the item that started it reads **Activated for 4 hours, until 13:30** (or **Activated until 16:00**, or **Activated indefinitely**) and stays live: move its slider to change the time, or click it to turn the cup off. The other slider is locked until the cup is off.
- **Stay awake with the lid closed** — see [Closed-lid mode](#closed-lid-mode)
- **Allow display to sleep** — on by default: the display turns off and the Mac locks by the system settings, while the Mac keeps working. Turn it off to keep the display on too
- **Launch at Login** — start Caffeine automatically. The cup is always empty at start
- **About** — version and build number (the build time in UTC)
- **Quit** (⌘Q)

While the cup is full:

| Situation | What happens |
|---|---|
| Screen unlocked | The Mac stays awake. The display turns off and the Mac locks as usual, unless **Allow display to sleep** is off: then the display stays on and the Mac doesn't lock by itself |
| Screen locked | The Mac keeps working, the display turns off as usual |
| Apple menu → Sleep | The Mac sleeps and the cup is emptied |
| Lid closed | The Mac sleeps, unless the closed-lid mode is on |

## Closed-lid mode

Turn on **Stay awake with the lid closed** in the menu. While the cup is full, closing the lid no longer puts the Mac to sleep. No administrator password is needed.

- While the lid can be closed, the menu bar shows a takeaway cup with a lid instead of the usual cup.
- Closing the lid **locks the screen**, unless an external display is connected.
- The mode is paused on battery at 20% or less.
- A closed Mac that stays awake gets warm. Don't put it in a bag.
- If the app crashes or is force-killed, a second Caffeine process (it shows up in Activity Monitor once the mode has been used) gives the lid back.

The mode uses a system call that Apple declares but does not document (`kPMSetClamshellSleepState`), and locking uses a private function. A future macOS update may break either.

## Building from source

Only the Xcode Command Line Tools are needed — full Xcode is not required. There are no other dependencies.

```bash
xcode-select --install   # once
./build.sh               # build into build/
./build.sh --install     # build and install into /Applications
```

## License

[MIT](LICENSE)
