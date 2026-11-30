#!/bin/zsh
set -euo pipefail

SOUND="${1:-/System/Library/Sounds/Glass.aiff}"
APP="/Applications/Pling.app"
LABEL="local.pling"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DIR="${0:A:h}"

if [[ ! -f "$SOUND" ]]; then
  echo "Sound file not found: $SOUND" >&2
  exit 1
fi
SOUND="${SOUND:A}"

mkdir -p "$APP/Contents/MacOS"
swiftc -O "$DIR/main.swift" -o "$APP/Contents/MacOS/Pling"
cp "$DIR/Info.plist" "$APP/Contents/Info.plist"
SIGNING_IDENTITY="Pling Local Signing"
if security find-certificate -c "$SIGNING_IDENTITY" >/dev/null 2>&1; then
  codesign --force --sign "$SIGNING_IDENTITY" "$APP"
else
  echo "No \"$SIGNING_IDENTITY\" certificate found; signing ad hoc. Full Disk Access must be re-added after every rebuild." >&2
  codesign --force --sign - "$APP"
fi

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$APP/Contents/MacOS/Pling</string>
    <string>$SOUND</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
</dict>
</plist>
PLIST

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Installed. Sound: $SOUND"
echo "Log: ~/Library/Logs/Pling.log"
