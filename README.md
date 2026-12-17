# SpaceLookUp

A lightweight macOS menu bar app that turns the **Space** key into an instant dictionary Look Up (`⌘⌃D`) trigger — automatically adapting to your active keyboard layout (QWERTY, Canary, Colemak, Dvorak, etc.).

## Features
- **Menu bar Control Center UI**: Click the dictionary icon in the menu bar to toggle ON/OFF (green dot indicator when active, dimmed outline when off).
- **`⌥Space` global shortcut**: Toggle SpaceLookUp ON or OFF from anywhere.
- **Layout-aware `⌘⌃D`**: Resolves whichever physical key outputs `"d"` in your active keyboard layout (e.g., physical `C` on Canary, physical `D` on QWERTY).
- **Non-intrusive when OFF**: Plain Space passes through untouched; modifier combos like `⌘Space` and `⇧Space` always pass through.

## Build & Run

```bash
chmod +x build_app.sh
./build_app.sh
open SpaceLookUp.app
```

## Permissions

SpaceLookUp requires **Accessibility** permission to intercept Space / `⌥Space` and send `⌘⌃D`:

1. Click the dictionary icon in the menu bar.
2. Click **Grant Accessibility Access…** (or **Open Accessibility Settings…** → **Privacy & Security** → **Accessibility**).
3. Enable **SpaceLookUp**.

## Tests

```bash
swift test
```
