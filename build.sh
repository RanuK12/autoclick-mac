#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="AutoClick"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

echo "🔨 Compilando $APP_NAME..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"

swiftc \
    -O \
    -parse-as-library \
    -framework SwiftUI \
    -framework AppKit \
    -framework CoreGraphics \
    -framework ApplicationServices \
    -framework Carbon \
    "$ROOT_DIR/Sources/AutoClickApp.swift" \
    "$ROOT_DIR/Sources/AutoClickModel.swift" \
    "$ROOT_DIR/Sources/OverlayWindows.swift" \
    "$ROOT_DIR/Sources/ContentView.swift" \
    -o "$MACOS_DIR/$APP_NAME"

cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS/Info.plist"

# Generate native .icns icon
ICONSET_DIR="$ROOT_DIR/.build_iconset/AppIcon.iconset"
rm -rf "$ROOT_DIR/.build_iconset"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" << 'EOF'
import AppKit

let outDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, filename) in sizes {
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
    rep.size = NSSize(width: px, height: px)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    let s = CGFloat(px)

    // Rounded squircle background
    let inset = s * 0.08
    let bgRect = rect.insetBy(dx: inset, dy: inset)
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: s * 0.22, yRadius: s * 0.22)
    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.16, green: 0.48, blue: 0.98, alpha: 1),
        ending: NSColor(calibratedRed: 0.26, green: 0.22, blue: 0.86, alpha: 1)
    )!
    gradient.draw(in: bgPath, angle: -45)

    // Target rings
    let center = NSPoint(x: s * 0.5, y: s * 0.5)
    for (radiusFactor, alpha, widthFactor) in [(0.29, 0.30, 0.03), (0.19, 0.72, 0.035)] {
        let r = s * radiusFactor
        let ring = NSBezierPath(ovalIn: NSRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        NSColor.white.withAlphaComponent(alpha).setStroke()
        ring.lineWidth = max(1.0, s * widthFactor)
        ring.stroke()
    }

    // Center dot
    let dotR = s * 0.055
    let dot = NSBezierPath(ovalIn: NSRect(x: center.x - dotR, y: center.y - dotR, width: dotR * 2, height: dotR * 2))
    NSColor.white.setFill()
    dot.fill()

    // Crisp pointer arrow pointing at center
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: s * 0.53, y: s * 0.48))
    arrow.line(to: NSPoint(x: s * 0.53, y: s * 0.20))
    arrow.line(to: NSPoint(x: s * 0.61, y: s * 0.28))
    arrow.line(to: NSPoint(x: s * 0.68, y: s * 0.17))
    arrow.line(to: NSPoint(x: s * 0.74, y: s * 0.21))
    arrow.line(to: NSPoint(x: s * 0.67, y: s * 0.32))
    arrow.line(to: NSPoint(x: s * 0.77, y: s * 0.33))
    arrow.close()
    NSColor.white.setFill()
    arrow.fill()
    NSColor(calibratedRed: 0.12, green: 0.18, blue: 0.52, alpha: 0.55).setStroke()
    arrow.lineWidth = max(0.8, s * 0.014)
    arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: URL(fileURLWithPath: "\(outDir)/\(filename)"))
    }
}
EOF

iconutil -c icns "$ICONSET_DIR" -o "$RES_DIR/AppIcon.icns"
rm -rf "$ROOT_DIR/.build_iconset"

# Ad-hoc sign with stable identifier so macOS Accessibility remembers permission
codesign --force --deep --sign - --identifier "com.ranuk.autoclick" "$APP_BUNDLE"

echo "✅ Compilación exitosa: $APP_BUNDLE"
