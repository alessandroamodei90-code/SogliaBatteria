#!/bin/bash
# Builds "Soglia Batteria.app" and moves it to /Applications (one copy only).
set -euo pipefail
cd "$(dirname "$0")"
T="$(uname -m)-apple-macos14.0"; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT
N="Soglia Batteria"; A="$B/$N.app"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
# Icon: swift Icona/crea-icona.swift Icona && iconutil -c icns Icona/SogliaBatteria.iconset -o Icona/SogliaBatteria.icns
cp Icona/SogliaBatteria.icns "$A/Contents/Resources/"
xcrun swiftc -O -swift-version 5 -target "$T" -parse-as-library Sources/*.swift -framework IOKit -o "$A/Contents/MacOS/SogliaBatteria"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.sogliabatteria</string>
<key>CFBundleName</key><string>$N</string>
<key>CFBundleExecutable</key><string>SogliaBatteria</string>
<key>CFBundleIconFile</key><string>SogliaBatteria</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleDevelopmentRegion</key><string>it</string>
</dict></plist>
P
codesign --force -s - "$A"
rm -rf "/Applications/$N.app"; mv "$A" "/Applications/$N.app"
echo "Installed /Applications/$N.app"
