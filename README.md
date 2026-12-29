# Brewbar

A native Mac menu bar app. Version 1.0 is being built.

## Build

Needs macOS 14 or newer to run, and Xcode 26 or newer with [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build.

```sh
xcodegen generate
open Brewbar.xcodeproj
```

`scripts/package.sh` makes a signed and notarised `Brewbar.dmg`. The credentials it needs are listed at the top of the file.
