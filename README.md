# SpaceLookUp

A lightweight macOS menu bar app + embedded Safari Web Extension that turns the **Space** key into an instant dictionary Look Up trigger:

- **Outside Safari**: Sends layout-aware `⌘⌃D` (automatically adapts to Canary, QWERTY, Colemak, Dvorak, etc.).
- **Inside Safari**:
  - **Over an image or video**: Sends layout-aware `⌘⌃D` (so macOS Live Text works on images and paused videos).
  - **Over text** (including `<a>` links, tables, etc., bypassing Safari's Link Preview): Reads the exact character under your cursor and up to 9 following characters (10 chars total), queries macOS's installed dictionaries from 10 chars down to 1 char for the longest hit, and opens macOS's native styled Dictionary popup for that word.
- **`⌥Space` global shortcut**: Toggle SpaceLookUp ON/OFF from anywhere (dimmed monochrome magnifying glass when OFF, macOS blue when ON).

## Build & Run

```bash
chmod +x build_app.sh
./build_app.sh
open SpaceLookUp.app
```

## Permissions & Enabling the Safari Extension

1. **Accessibility**: Click the magnifying glass in the menu bar → **Grant Accessibility Access…** → enable **SpaceLookUp** in **System Settings → Privacy & Security → Accessibility**.
2. **Safari Extension** (since the local build is ad-hoc signed):
   - Open **Safari → Settings → Advanced** and check **Show features for web developers** (if not already enabled).
   - Open **Safari → Settings → Developer** and check **Allow unsigned extensions**.
   - Open **Safari → Settings → Extensions**, enable **SpaceLookUp**, and allow it on **All Websites**.

## Tests

```bash
swift test
```
