#!/bin/zsh
# Builds Darkroom with SwiftPM, assembles build/Darkroom.app, signs it ad hoc, installs it in
# /Applications (replacing the copy there) and launches it.
#   scripts/build-app.sh               build, sign, install
#   NO_INSTALL=1 scripts/build-app.sh  only build/Darkroom.app
#
# Icon (dark, neutral charcoal): ICON_SAT=0.02 ICON_BRI=0.16 Selfmade Utilities/IconKit/Reeder/make-icon-dark.swift camera.aperture 220 out.png 0.53 -> make-icns.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product DarkroomApp
APP="build/Darkroom.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/DarkroomApp "$APP/Contents/MacOS/Darkroom"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - --identifier "local.darkroom.Darkroom" "$APP"
codesign --verify --strict "$APP"

if [[ "${NO_INSTALL:-0}" != "1" ]]; then
    osascript -e 'tell application id "local.darkroom.Darkroom" to quit' 2>/dev/null || true
    for _ in {1..50}; do pgrep -qf "/Applications/Darkroom.app/Contents/MacOS/Darkroom" || break; sleep 0.1; done
    rm -rf "/Applications/Darkroom.app"
    ditto "$APP" "/Applications/Darkroom.app"
    open "/Applications/Darkroom.app"
fi
