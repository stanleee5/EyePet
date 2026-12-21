#!/bin/bash
# EyePet.app 번들을 빌드한다. 사용법: ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

DEVELOPMENT=false
if [[ "${1:-}" == "--development" ]]; then
    DEVELOPMENT=true
    shift
fi

swift build -c release "$@"
swift tools/icons/app_icon.swift
iconutil -c icns build/EyePet.iconset -o build/EyePet.icns

APP="build/EyePet.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/EyePet "$APP/Contents/MacOS/EyePet"
cp build/EyePet.icns "$APP/Contents/Resources/"
mkdir -p Characters
cp -R Characters "$APP/Contents/Resources/Characters"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>EyePet</string>
    <key>CFBundleDisplayName</key><string>EyePet</string>
    <key>CFBundleIdentifier</key><string>local.eyepet</string>
    <key>CFBundleExecutable</key><string>EyePet</string>
    <key>CFBundleIconFile</key><string>EyePet.icns</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>EyePetDevelopment</key><$DEVELOPMENT/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "✅ 빌드 완료: $(pwd)/$APP"
