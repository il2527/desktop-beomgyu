#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
APP="build/Beomgyu Desktop.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -module-cache-path /private/tmp/beomgyu-swift-cache Sources/main.swift -o "$APP/Contents/MacOS/BeomgyuDesktop" -framework AppKit -framework UniformTypeIdentifiers -framework WebKit
cp assets/beomgyu-standing.png assets/beomgyu-walk-right.png assets/beomgyu-celebrate.png assets/beomgyu-run-0.png assets/beomgyu-run-1.png "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/hug-frames"
cp assets/hug-frames/*.png assets/hug-frames/frames.json "$APP/Contents/Resources/hug-frames/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>BeomgyuDesktop</string>
<key>CFBundleIdentifier</key><string>local.desktop.beomgyu</string>
<key>CFBundleName</key><string>Beomgyu Desktop</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
python3 tools/bundle-current-interface.py
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string 1.1.0" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion 110" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
