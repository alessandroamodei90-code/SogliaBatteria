#!/bin/bash
# Builds "Soglia Batteria.app" and moves it to /Applications (one copy only).
#   build.sh            build and install
#   build.sh <folder>   build into that folder, install nothing
# With the full Xcode it adds the layered macOS 26 icon and the Shortcuts actions; with the Command Line
# Tools alone the app still builds, with the flat icon and without the actions.
set -euo pipefail
cd "$(dirname "$0")"
T="$(uname -m)-apple-macos14.0"; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT
N="Soglia Batteria"; A="$B/$N.app"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
X="$(xcode-select -p)"; FULL=""; xcrun -f actool >/dev/null 2>&1 && xcrun -f appintentsmetadataprocessor >/dev/null 2>&1 && FULL=1
ICON=""
if [ -n "$FULL" ]; then
  xcrun actool Icona/SogliaBatteria.icon --compile "$A/Contents/Resources" --app-icon SogliaBatteria --platform macosx \
    --minimum-deployment-target 14.0 --output-partial-info-plist "$B/icon.plist" --errors --warnings --output-format human-readable-text
  [ -f "$A/Contents/Resources/Assets.car" ] || { echo "actool made no Assets.car" >&2; exit 1; }
  ICON="<key>CFBundleIconName</key><string>SogliaBatteria</string>"
fi
# Flat icon, for older systems: swift Icona/crea-icona.swift Icona && iconutil -c icns Icona/SogliaBatteria.iconset -o Icona/SogliaBatteria.icns
[ -f "$A/Contents/Resources/SogliaBatteria.icns" ] || cp Icona/SogliaBatteria.icns "$A/Contents/Resources/"
echo '["AppIntent","AppEnum","AppEntity","EntityQuery","TransientEntity","DynamicOptionsProvider","AppShortcutsProvider","AppShortcutProviding","AnyResolverProviding","AppIntentsPackage"]' > "$B/protocols.json"
xcrun swiftc -O -wmo -swift-version 5 -target "$T" -module-name SogliaBatteria -parse-as-library Sources/*.swift -framework IOKit \
  -emit-const-values-path "$B/app.swiftconstvalues" -Xfrontend -const-gather-protocols-file -Xfrontend "$B/protocols.json" \
  -o "$A/Contents/MacOS/SogliaBatteria"
if [ -n "$FULL" ]; then
  ls "$PWD"/Sources/*.swift > "$B/sources.txt"; echo "$B/app.swiftconstvalues" > "$B/values.txt"
  xcrun appintentsmetadataprocessor --output "$A/Contents/Resources" --toolchain-dir "$X/Toolchains/XcodeDefault.xctoolchain" \
    --module-name SogliaBatteria --sdk-root "$(xcrun --show-sdk-path)" --xcode-version "$(xcodebuild -version | awk '/Build/{print $3}')" \
    --platform-family macOS --deployment-target 14.0 --target-triple "$T" --source-file-list "$B/sources.txt" \
    --swift-const-vals-list "$B/values.txt" --no-app-shortcuts-localization --force
  [ -d "$A/Contents/Resources/Metadata.appintents" ] || { echo "no Shortcuts metadata" >&2; exit 1; }
fi
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.sogliabatteria</string>
<key>CFBundleName</key><string>$N</string>
<key>CFBundleExecutable</key><string>SogliaBatteria</string>
<key>CFBundleIconFile</key><string>SogliaBatteria</string>$ICON
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.4</string>
<key>CFBundleVersion</key><string>5</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleDevelopmentRegion</key><string>it</string>
</dict></plist>
P
# Shortcuts runs the actions only if the signature has a Team ID (a free Apple ID added to Xcode is enough to get
# an "Apple Development" certificate). Without one the app works, but its actions fail with "could not communicate".
ID="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development/{print $2; exit}')}"
[ -n "$ID" ] || echo "note: no Apple Development certificate, local signature: the Shortcuts actions will not run"
codesign --force -s "${ID:--}" "$A"
if [ -n "${1:-}" ]; then mkdir -p "$1"; rm -rf "$1/$N.app"; mv "$A" "$1/"; echo "Built $1/$N.app"; exit 0; fi
rm -rf "/Applications/$N.app"; mv "$A" "/Applications/$N.app"
echo "Installed /Applications/$N.app"
