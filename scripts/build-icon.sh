#!/bin/bash
# Rebuild the compiled icons from Resources/AppIcon.icon. Needs Xcode 26 or later;
# the results are committed so that building the app doesn't.
set -euo pipefail
cd "$(dirname "$0")/.."
ICTOOL="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Assets.car holds the layered icon for macOS 26 and later.
xcrun actool Resources/AppIcon.icon --compile "$WORK" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 14.0 --output-partial-info-plist "$WORK/partial.plist" >/dev/null

# actool's icns stops at 256 pixels, so add the larger sizes for older macOS and the installer.
"$ICTOOL" Resources/AppIcon.icon --export-image --output-file "$WORK/full.png" --platform macOS \
  --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null
iconutil -c iconset "$WORK/AppIcon.icns" -o "$WORK/AppIcon.iconset"
cat > "$WORK/resize.swift" <<'SWIFT'
import AppKit
let work = CommandLine.arguments[1]
let art = NSImage(contentsOfFile: work + "/full.png")!
/// The standard macOS icon grid: 824 points of artwork in 1024, with a soft shadow.
func write(_ pixels: Int, to path: String, margin: Bool = true) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.imageInterpolation = .high
    let unit = CGFloat(pixels) / 1024
    if margin {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.3)
        shadow.shadowOffset = NSSize(width: 0, height: -10 * unit)
        shadow.shadowBlurRadius = 20 * unit
        shadow.set()
    }
    art.draw(in: margin ? NSRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
                        : NSRect(x: 0, y: 0, width: pixels, height: pixels))
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
for (points, scale) in [(32, 1), (32, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    write(points * scale, to: work + "/AppIcon.iconset/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png")
}
write(256, to: "website/podsbar/dist/assets/app-icon.png", margin: false)
SWIFT
swift "$WORK/resize.swift" "$WORK"
iconutil -c icns "$WORK/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$WORK/Assets.car" Resources/Assets.car
echo "Updated Resources/AppIcon.icns, Resources/Assets.car, and the website icon"
