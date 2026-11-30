#!/bin/zsh
set -euo pipefail

APP="/Applications/Pling.app"
DIR="${0:A:h}"

mkdir -p "$APP/Contents/MacOS"
swiftc -O "$DIR/main.swift" -o "$APP/Contents/MacOS/Pling"
cp "$DIR/Info.plist" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

"$DIR/set-sound.sh" "${1:-/System/Library/Sounds/Glass.aiff}"
echo "Installed $APP"
echo "Log: ~/Library/Logs/Pling.log"
