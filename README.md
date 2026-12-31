# Brewbar

A native Mac menu bar app. One small live icon shows three readings, unfolds when you point at it, and opens a glass panel when you click it. Version 1.0 is being tested and is not released yet.

- **Your Mac:** battery, Wi-Fi, Bluetooth, sound, network with a speed test, memory, processor, storage with eject, and Caffeine to keep it awake.
- **Claude:** how much of your session and week is used, when they reset, and the pace you are on. Needs Claude Code with a Pro or Max plan.
- **Prayer times:** calculated on your Mac for about 60 cities, with optional alerts.
- **Capture and Studio:** take an area, a window or the screen, cover private details, add arrows and text, and export.
- **Yours:** five icon shapes, nine colours, profiles, shortcuts, and 12 languages.

## Privacy

Everything stays on your Mac. Brewbar has no account and no tracking. It goes online only to time how fast the internet answers while the Network page is open, and to run the speed test when you ask.

Claude usage is off until you press Connect. Brewbar then puts a small script in front of your Claude Code status line, which keeps only the two percentages and their reset times. Your own status line keeps working, and Disconnect puts everything back. Brewbar never reads your conversations or your login.

## Build

Needs macOS 14 or newer to run, and Xcode 26 or newer with [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build.

```sh
xcodegen generate
open Brewbar.xcodeproj
```

`scripts/package.sh` makes a signed and notarised `Brewbar.dmg`. The credentials it needs are listed at the top of the file. `swift Tools/make-icon.swift` draws the app icon again after a change to `Tools/app-icon.svg`.
