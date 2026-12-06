#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="UsageDashboard"
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
mkdir -p /tmp/swiftpm-cache /tmp/clang-cache
export CLANG_MODULE_CACHE_PATH=/tmp/clang-cache
export SWIFTPM_MODULECACHE_OVERRIDE=/tmp/clang-cache
export TMPDIR=/tmp

SWIFT_FLAGS=(--disable-sandbox --scratch-path /tmp/usagedashboard-build --cache-path /tmp/swiftpm-cache -Xswiftc -module-cache-path -Xswiftc /tmp/clang-cache)
swift build -c release "${SWIFT_FLAGS[@]}"

BIN_PATH="$(swift build -c release "${SWIFT_FLAGS[@]}" --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: release binary not found at $BIN_PATH" >&2
  exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Generate AppIcon.icns directly using Swift + CoreGraphics
ICNS_OUT="$RESOURCES_DIR/AppIcon.icns"

swift -module-cache-path /tmp/clang-cache - "$ICNS_OUT" <<'SWIFT'
import AppKit
import Foundation

let outPath = CommandLine.arguments[1]
let entries: [(Int, String)] = [
    (16, "icp4"),
    (32, "icp5"),
    (64, "icp6"),
    (128, "ic07"),
    (256, "ic08"),
    (512, "ic09"),
    (1024, "ic10"),
    (64, "ic11"),
    (256, "ic12"),
    (512, "ic13")
]

func renderIconPNG(px: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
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
    ) else { return nil }
    rep.size = NSSize(width: px, height: px)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let size = NSSize(width: px, height: px)
    let rect = NSRect(origin: .zero, size: size)
    let radius = CGFloat(px) * 0.22
    let path = NSBezierPath(roundedRect: rect.insetBy(dx: CGFloat(px) * 0.04, dy: CGFloat(px) * 0.04), xRadius: radius, yRadius: radius)

    let bgGrad = NSGradient(colors: [
        NSColor(srgbRed: 0.05, green: 0.06, blue: 0.10, alpha: 1.0),
        NSColor(srgbRed: 0.09, green: 0.07, blue: 0.16, alpha: 1.0)
    ])!
    bgGrad.draw(in: path, angle: -45)

    NSColor(srgbRed: 0.13, green: 0.95, blue: 0.66, alpha: 0.75).setStroke()
    path.lineWidth = max(1.5, CGFloat(px) * 0.025)
    path.stroke()

    let center = NSPoint(x: CGFloat(px) / 2.0, y: CGFloat(px) / 2.0)
    let ringRadius = CGFloat(px) * 0.27
    let bgRing = NSBezierPath()
    bgRing.appendArc(withCenter: center, radius: ringRadius, startAngle: 0, endAngle: 360)
    NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10).setStroke()
    bgRing.lineWidth = max(2.0, CGFloat(px) * 0.07)
    bgRing.stroke()

    let activeRing = NSBezierPath()
    activeRing.appendArc(withCenter: center, radius: ringRadius, startAngle: 90, endAngle: -195, clockwise: true)
    NSColor(srgbRed: 0.13, green: 0.95, blue: 0.66, alpha: 1.0).setStroke()
    activeRing.lineWidth = max(2.0, CGFloat(px) * 0.07)
    activeRing.lineCapStyle = .round
    activeRing.stroke()

    let dotSize = CGFloat(px) * 0.14
    let dotRect = NSRect(x: center.x - dotSize / 2, y: center.y - dotSize / 2, width: dotSize, height: dotSize)
    NSColor(srgbRed: 0.96, green: 0.62, blue: 0.04, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: dotRect).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

var body = Data()
var pngCache: [Int: Data] = [:]
for (px, fourCC) in entries {
    let png = pngCache[px] ?? renderIconPNG(px: px)
    if let png {
        pngCache[px] = png
        body.append(contentsOf: fourCC.utf8.prefix(4))
        appendUInt32BE(&body, UInt32(8 + png.count))
        body.append(png)
    }
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(&icns, UInt32(8 + body.count))
icns.append(body)
try icns.write(to: URL(fileURLWithPath: outPath))
SWIFT
rm -rf "$BUILD_DIR/AppIcon.iconset"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>UsageDashboard</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>org.usagedashboard.UsageDashboard</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>UsageDashboard</string>
  <key>CFBundleDisplayName</key>
  <string>UsageDashboard</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

STAGE_ROOT="$(mktemp -d /tmp/ud-stage.XXXXXX)"
STAGE_APP="$STAGE_ROOT/$APP_NAME.app"
cp -R "$APP_DIR" "$STAGE_APP"
if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$STAGE_APP"
fi
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$STAGE_APP"
  codesign --verify --deep --strict "$STAGE_APP"
fi

rm -rf "$APP_DIR"
ditto --norsrc "$STAGE_APP" "$APP_DIR"
ditto -c -k --keepParent --norsrc "$STAGE_APP" "$BUILD_DIR/$APP_NAME.app.zip"
rm -rf "$STAGE_ROOT"

echo "Packaged app bundle at: $APP_DIR"
echo "Clean-signed archive at: $BUILD_DIR/$APP_NAME.app.zip"
