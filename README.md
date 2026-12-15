# SpaceLookUp

A macOS menu bar app with an ON/OFF toggle that turns the **Space** key into an instant dictionary Look Up trigger:

- **Toggled OFF**: Does nothing; Space works normally everywhere.
- **Toggled ON**:
  - **Over regular text**: Consumes Space and sends `⌘⌃D` (macOS native Look Up).
  - **Over Live Text in an image** (e.g. Preview, Photos, Quick Look, Safari `<img>`): Consumes Space, right-clicks at the cursor, and triggers the context menu's **Look Up “…”** item for whatever word is selected.
  - Modifier combinations like `⌘Space`, `⇧Space`, etc. pass through untouched.

## Build & Run

```bash
chmod +x build_app.sh
./build_app.sh
open SpaceLookUp.app
```

Look for the **book icon** in your macOS menu bar (`book` when OFF, `book.fill` when ON).

## Permissions

SpaceLookUp needs **Accessibility** permission to intercept Space, inspect the element under your cursor, send `⌘⌃D` / right-click, and click the `Look Up “…”` menu item:

1. Click the book icon in the menu bar.
2. Click **Grant Access** (or **Open Settings** → **Privacy & Security** → **Accessibility**).
3. Enable **SpaceLookUp**.

## Tests

```bash
swift test
```
