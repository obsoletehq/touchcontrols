# TouchControls

A native macOS Swift + SwiftUI background app that turns your MacBook trackpad edges into customizable controls for volume, display brightness, keyboard backlight, Mission Control, media playback, shortcuts, and more.

<img src="assets/preview.png" alt="TouchControls preview" />
<img width="1344" height="336" alt="obsolete-banner2" src="https://github.com/user-attachments/assets/71f7e079-05a7-42c2-8f8a-ecf912da3dd7" />

## Status

> **Note:** This project is most likely a one-shot build and is poorly maintained. Expect limited updates, rough edges, and minimal support — pull requests will still be reviewed and merged if they are good.

## Features

- **Four customizable trackpad edges** — Left, Right, Top, and Bottom edges with 1, 2, or 3 fingers, single-direction or bidirectional slides, optional modifier keys, sensitivity, deadzone, active span range, and per-gesture edge width.
- **Built-in actions**:
  - Continuous: System Volume, Display Brightness, Keyboard Backlight, Vertical / Horizontal Scroll
  - Discrete: Play / Pause, Next / Previous Track, Toggle Mute, Mission Control, App Exposé, Show Desktop, Previous / Next Space, Back / Forward, Zoom In / Out, Lock Screen, Sleep Display, Custom Keyboard Shortcuts, and Shell Commands
- **Isolated edge input** — blocks cursor movement, scrolling, and system swipes in other apps once a gesture locks (requires macOS Accessibility permission).
- **Silent background mode** — no Dock icon and no menu bar icon; close the window and it keeps running, re-open `TouchControls.app` anytime to customize.
- **Native macOS UI** — SwiftUI + Liquid Glass on macOS 26+ (with `.ultraThinMaterial` fallback on macOS 15), SF Symbols, Launch at Login, Live Trackpad visualizer, floating HUD, and a first-launch Setup Assistant.
- **Config backup** — JSON import/export with confirmation warnings for imported shell commands, stored at `~/Library/Application Support/TouchControls/config.json`.

## Requirements

- macOS 15.0 or newer (macOS 26+ recommended for Liquid Glass)
- Xcode / Swift 6 toolchain (to build from source)
- A built-in or external Apple Force Touch / Multitouch trackpad
- **Accessibility permission** (required on first launch for input isolation and synthetic shortcuts)

## Build & Run

```bash
# Run unit tests
swift test

# Build and ad-hoc sign build/TouchControls.app
./scripts/build_app.sh

# Launch
open "build/TouchControls.app"
```

Move `build/TouchControls.app` into `/Applications` if you want to enable **Launch at Login**.

## Project Layout

```text
Sources/
├── TouchControlsCore/
│   ├── Engine/    # MultitouchSupport bridge, touch samples, gesture recognition engine
│   ├── Models/    # Gesture configs, defaults, debounced JSON store
│   └── System/    # CoreAudio, DisplayServices, CoreBrightness, input isolation, actions
└── TouchControls/ # SwiftUI app, Liquid Glass chrome, Setup Assistant, live trackpad, HUD
Tests/
└── TouchControlsTests/
Resources/         # Info.plist, AppIcon.icns
scripts/           # build_app.sh
```

## License

Licensed under the [GNU General Public License v3.0](LICENSE).
