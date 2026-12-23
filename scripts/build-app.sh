#!/bin/bash
# Builds and signs the app.
#   scripts/build-app.sh          -> build/StepAway.app
#   scripts/build-app.sh release  -> build/StepAway.app for Apple silicon and Intel, plus build/StepAway.zip
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="1.0"
FLAGS=(-c release --product StepAway)
case "${1:-prod}" in
    release) FLAGS+=(--arch arm64 --arch x86_64 --scratch-path .build/universal) ;;
    prod) ;;
    *) echo "Usage: $0 [prod|release]" >&2; exit 2 ;;
esac

swift build "${FLAGS[@]}"
APP="build/StepAway.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/de.lproj"
cp "$(swift build "${FLAGS[@]}" --show-bin-path)/StepAway" "$APP/Contents/MacOS/StepAway"
strip -x "$APP/Contents/MacOS/StepAway"

cat >"$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.stepaway</string>
    <key>CFBundleName</key><string>StepAway</string>
    <key>CFBundleDisplayName</key><string>StepAway</string>
    <key>CFBundleExecutable</key><string>StepAway</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSCameraReactionEffectGesturesEnabledDefault</key><false/>
    <key>NSCameraUsageDescription</key><string>StepAway takes a photo when someone comes close to your Mac or touches it. It never uploads your photos.</string>
</dict>
</plist>
PLIST
cat >"$APP/Contents/Resources/en.lproj/InfoPlist.strings" <<'STRINGS'
"NSCameraUsageDescription" = "StepAway takes a photo when someone comes close to your Mac or touches it. It never uploads your photos.";
STRINGS
cat >"$APP/Contents/Resources/de.lproj/InfoPlist.strings" <<'STRINGS'
"CFBundleDisplayName" = "Nachtwache";
"NSCameraUsageDescription" = "Nachtwache macht ein Foto, wenn jemand deinem Mac nah kommt oder ihn berührt. Sie lädt deine Fotos nirgends hoch.";
STRINGS

# Hardened runtime: other programs cannot inject code and use the camera permission. The camera is the only entitlement.
ENT="build/StepAway.entitlements"
cat >"$ENT" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.device.camera</key><true/>
</dict>
</plist>
PLIST
codesign --force --options runtime --entitlements "$ENT" --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built: $APP"
if [ "${1:-prod}" = release ]; then
    rm -f build/StepAway.zip
    (cd build && zip -qryX StepAway.zip StepAway.app)
    echo "Packed: build/StepAway.zip"
fi
