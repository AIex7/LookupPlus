#!/bin/bash
set -euo pipefail

APP_NAME="SpaceLookUp"
BUNDLE_ID="com.local.SpaceLookUp"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"

cd "${ROOT_DIR}"

echo "Building ${APP_NAME} (release)..."
swift build -c release ${SWIFT_BUILD_FLAGS:-}

BIN_PATH="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/${APP_NAME}"

rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${BIN_PATH}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

# Generate a crisp macOS AppIcon.icns directly in Swift (PNG-backed ICNS chunks)
swift - "${APP_BUNDLE}/Contents/Resources/AppIcon.icns" <<'SWIFT'
import AppKit
import Foundation

let outPath = CommandLine.arguments[1]
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

func renderIconPNG(px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = s * 0.08
    let cardRect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = cardRect.width * 0.225
    let path = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)

    // Clean dark-slate macOS squircle background
    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.21, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.13, alpha: 1.0)
    )!
    gradient.draw(in: path, angle: -90)

    // Subtle edge highlight
    NSColor.white.withAlphaComponent(0.12).setStroke()
    path.lineWidth = max(1, s * 0.012)
    path.stroke()

    // Crisp magnifying glass symbol in macOS blue
    let symConfig = NSImage.SymbolConfiguration(pointSize: s * 0.44, weight: .semibold)
    if let symbol = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?
        .withSymbolConfiguration(symConfig) {
        let tintedSym = NSImage(size: symbol.size, flipped: false) { r in
            symbol.draw(in: r)
            NSColor(calibratedRed: 0.22, green: 0.56, blue: 1.0, alpha: 1.0).set()
            r.fill(using: .sourceAtop)
            return true
        }
        let symRect = NSRect(
            x: (s - tintedSym.size.width) / 2,
            y: (s - tintedSym.size.height) / 2,
            width: tintedSym.size.width,
            height: tintedSym.size.height
        )
        tintedSym.draw(in: symRect)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var body = Data()
for (fourCC, px) in entries {
    let png = renderIconPNG(px: px)
    var chunkLen = UInt32(png.count + 8).bigEndian
    body.append(fourCC.data(using: .ascii)!)
    body.append(Data(bytes: &chunkLen, count: 4))
    body.append(png)
}

var icns = Data()
icns.append("icns".data(using: .ascii)!)
var totalLen = UInt32(body.count + 8).bigEndian
icns.append(Data(bytes: &totalLen, count: 4))
icns.append(body)

try icns.write(to: URL(fileURLWithPath: outPath))
SWIFT

cat > "${APP_BUNDLE}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - "${APP_BUNDLE}"

echo "Built ${APP_BUNDLE}"
echo "Launch with: open \"${APP_BUNDLE}\""
