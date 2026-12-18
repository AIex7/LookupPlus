#!/bin/bash
set -euo pipefail

APP_NAME="SpaceLookUp"
BUNDLE_ID="com.local.SpaceLookUp"
EXT_NAME="SpaceLookUpExtension"
EXT_BUNDLE_ID="${BUNDLE_ID}.Extension"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
EXT_BUNDLE="${APP_BUNDLE}/Contents/PlugIns/${EXT_NAME}.appex"

cd "${ROOT_DIR}"

echo "Building ${APP_NAME} (release)..."
swift build -c release ${SWIFT_BUILD_FLAGS:-}

BIN_PATH="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/${APP_NAME}"
SDK_PATH="$(xcrun --show-sdk-path)"

rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"
mkdir -p "${EXT_BUNDLE}/Contents/MacOS"
mkdir -p "${EXT_BUNDLE}/Contents/Resources"

cp "${BIN_PATH}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

echo "Building ${EXT_NAME}.appex..."
swiftc -O \
    -parse-as-library \
    -application-extension \
    -target arm64-apple-macosx13.0 \
    -sdk "${SDK_PATH}" \
    -module-name "${EXT_NAME}" \
    -framework Foundation \
    -framework SafariServices \
    -Xlinker -e -Xlinker _NSExtensionMain \
    "${ROOT_DIR}/SafariExtension/SafariWebExtensionHandler.swift" \
    -o "${EXT_BUNDLE}/Contents/MacOS/${EXT_NAME}"

cp "${ROOT_DIR}/SafariExtension/Resources/manifest.json" "${EXT_BUNDLE}/Contents/Resources/"
cp "${ROOT_DIR}/SafariExtension/Resources/background.js" "${EXT_BUNDLE}/Contents/Resources/"
cp "${ROOT_DIR}/SafariExtension/Resources/content.js" "${EXT_BUNDLE}/Contents/Resources/"
cp "${ROOT_DIR}/SafariExtension/Resources/youtube-livetext.js" "${EXT_BUNDLE}/Contents/Resources/"
cp "${ROOT_DIR}/SafariExtension/Resources/youtube-livetext.css" "${EXT_BUNDLE}/Contents/Resources/"

# Generate AppIcon.icns for the app AND PNG icons (48, 96, 128) for the Safari extension
swift - "${APP_BUNDLE}/Contents/Resources/AppIcon.icns" "${EXT_BUNDLE}/Contents/Resources" <<'SWIFT'
import AppKit
import Foundation

let icnsPath = CommandLine.arguments[1]
let extResDir = CommandLine.arguments[2]

let icnsEntries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

func renderIconPNG(px: Int, monochrome: Bool = false) -> Data {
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

    if monochrome {
        // Pure monochrome charcoal gradient background for the Safari extension icon
        let gradient = NSGradient(
            starting: NSColor(calibratedWhite: 0.20, alpha: 1.0),
            ending: NSColor(calibratedWhite: 0.10, alpha: 1.0)
        )!
        gradient.draw(in: path, angle: -90)
    } else {
        // Clean dark-slate macOS squircle background
        let gradient = NSGradient(
            starting: NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.21, alpha: 1.0),
            ending: NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.13, alpha: 1.0)
        )!
        gradient.draw(in: path, angle: -90)
    }

    // Subtle edge highlight
    NSColor.white.withAlphaComponent(0.12).setStroke()
    path.lineWidth = max(1, s * 0.012)
    path.stroke()

    // Crisp magnifying glass symbol (white for monochrome extension icon, macOS blue for app icon)
    let symColor = monochrome
        ? NSColor(calibratedWhite: 0.96, alpha: 1.0)
        : NSColor(calibratedRed: 0.22, green: 0.56, blue: 1.0, alpha: 1.0)
    let symConfig = NSImage.SymbolConfiguration(pointSize: s * 0.44, weight: .semibold)
    if let symbol = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?
        .withSymbolConfiguration(symConfig) {
        let tintedSym = NSImage(size: symbol.size, flipped: false) { r in
            symbol.draw(in: r)
            symColor.set()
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
for (fourCC, px) in icnsEntries {
    let png = renderIconPNG(px: px, monochrome: false)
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
try icns.write(to: URL(fileURLWithPath: icnsPath))

for px in [48, 96, 128] {
    let png = renderIconPNG(px: px, monochrome: true)
    let url = URL(fileURLWithPath: extResDir).appendingPathComponent("icon-\(px).png")
    try png.write(to: url)
}
SWIFT

cat > "${EXT_BUNDLE}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${EXT_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${EXT_BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.Safari.web-extension</string>
        <key>NSExtensionPrincipalClass</key>
        <string>SafariWebExtensionHandler</string>
    </dict>
</dict>
</plist>
EOF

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

codesign --force --sign - "${EXT_BUNDLE}"
codesign --force --sign - "${APP_BUNDLE}"

echo "Built ${APP_BUNDLE} (with embedded ${EXT_NAME}.appex)"
echo "Launch with: open \"${APP_BUNDLE}\""
