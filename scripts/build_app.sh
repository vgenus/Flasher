#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Flasher40Hz"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: built binary not found at $BIN_PATH" >&2
    exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"

# Generate a crisp square-wave macOS AppIcon.icns
ICONSET_DIR="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import Foundation

let outDir = CommandLine.arguments[1]

func renderIcon(px: Int) -> Data {
    let size = CGSize(width: px, height: px)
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
    rep.size = size

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(px)
    let inset = s * 0.06
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: s * 0.22, yRadius: s * 0.22)

    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.10, green: 0.12, blue: 0.22, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.10, alpha: 1.0)
    )!
    gradient.draw(in: bgPath, angle: -90)

    // Square wave path (two crisp cycles)
    let wave = NSBezierPath()
    wave.lineWidth = max(2.0, s * 0.065)
    wave.lineCapStyle = .square
    wave.lineJoinStyle = .miter

    let lowY = s * 0.34
    let highY = s * 0.66
    let x0 = s * 0.18
    let step = (s * 0.64) / 4.0

    wave.move(to: NSPoint(x: x0, y: lowY))
    wave.line(to: NSPoint(x: x0, y: highY))
    wave.line(to: NSPoint(x: x0 + step, y: highY))
    wave.line(to: NSPoint(x: x0 + step, y: lowY))
    wave.line(to: NSPoint(x: x0 + step * 2, y: lowY))
    wave.line(to: NSPoint(x: x0 + step * 2, y: highY))
    wave.line(to: NSPoint(x: x0 + step * 3, y: highY))
    wave.line(to: NSPoint(x: x0 + step * 3, y: lowY))
    wave.line(to: NSPoint(x: x0 + step * 4, y: lowY))

    NSColor(calibratedRed: 0.98, green: 0.88, blue: 0.62, alpha: 1.0).setStroke()
    wave.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in sizes {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try renderIcon(px: px).write(to: url)
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$(dirname "$ICONSET_DIR")"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Flasher40Hz</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.flasher40hz.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Flasher 40 Hz</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
PLIST

echo "Built app bundle: $APP_BUNDLE"
