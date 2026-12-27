# Pawnter

A Mac menu bar app that turns your mouse pointer into a small animated cat. It walks after your pointer, swats when you click, hangs on when you drag, rolls when you scroll, and naps when you stop.

![Every coat and pose](art/overview.png)

## Setup

You need a Mac with **macOS 14 or newer**. There is no download yet, so you build the app yourself. It takes a few minutes.

**1. Install Apple's Command Line Tools** (skip this if you already have them or Xcode)

```bash
xcode-select --install
```

**2. Get the code**

```bash
git clone https://github.com/Andrew1207-Yang/pawnter.git
cd pawnter
```

**3. Build the app**

```bash
./build.sh
```

The first build takes about a minute. You may see messages about `xcrun` and `XCTest` marked as warnings or errors. They are harmless. The build worked if the last line starts with `Built`.

**4. Move it to Applications and open it**

```bash
mv Pawnter.app /Applications/
open /Applications/Pawnter.app
```

Your normal pointer disappears, the cat appears, and the settings window opens. Pawnter needs no special permissions.

> **Want your normal pointer back?** Press **⌃⌥⌘C** (Control-Option-Command-C) to turn Pawnter on or off from anywhere. Quitting the app also brings it back.

## Using it

Click the cat icon in the menu bar to change coat or mode, open Settings, or quit.

| Tab | What you can change |
| --- | --- |
| **Cat** | Eight coats or your own colours, size, outline, bandana or bell |
| **Pointer** | Cat replaces the pointer, cat walks beside it, or a custom pointer with no cat. Also the marker's shape, colour and size |
| **Behaviour** | Which moves the cat makes, nap delay, sounds, hiding from screenshots, open at login |

Clicks land on the tip of the arrow marker, or the centre of the paw and dot.

## Updating

Quit Pawnter, then run this in the `pawnter` folder:

```bash
git pull && ./build.sh && rm -rf /Applications/Pawnter.app && mv Pawnter.app /Applications/
```

## Uninstalling

Turn off **Open at login** in Settings if you used it, quit Pawnter, then run:

```bash
rm -rf /Applications/Pawnter.app
defaults delete local.pawnter.app
```

## Troubleshooting

- **The normal pointer flashes over the Dock.** macOS gives the Dock control of the pointer. Pawnter hides it again within a moment.
- **The marker stays the same over text and links.** This is expected. Choose *Cat walks beside my pointer* to keep the normal pointer.
- **macOS blocks a copy someone sent you.** The app isn't notarized by Apple. Build it on your own Mac with the steps above.
- **The normal pointer shows as well as the cat after a macOS update.** Hiding it relies on an undocumented macOS feature that an update could change.

Pawnter has been tested on macOS 26 with Apple silicon. Intel Macs and older versions are untested.

## For developers

Everything is Swift, with no dependencies. The cat is drawn from vector shapes in code, and `build.sh` also exports it to `art/` as SVG files.

| File in `Sources/Pawnter` | What it does |
| --- | --- |
| `CatArt.swift`, `Coat.swift` | The drawings, poses and colours |
| `Engine.swift` | Decides where the cat goes and what it does |
| `Overlay.swift`, `PointerHider.swift` | The on-screen windows and hiding the pointer |
| `SettingsView.swift`, `App.swift` | Settings, menu and hotkey |
| `Sounds.swift` | Synthesised meow and pat |

Run the behaviour checks after building:

```bash
.build/release/Pawnter --self-test
```

## Credits

The idea was inspired by [Cat cursor](https://www.catcursor.space). Pawnter is a separate project, not affiliated with it, and all of its code, artwork and sounds are original.

## License

[MIT](LICENSE). This covers the code and the artwork.
