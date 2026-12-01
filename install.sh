#!/bin/zsh
set -euo pipefail

DIR="${0:A:h}"
SUPPORT="$HOME/Library/Application Support/Pling"
WATCHER="$SUPPORT/pling-watcher"
APP="/Applications/Pling.app"
AGENTS="$HOME/Library/LaunchAgents"
TARGET="$(uname -m)-apple-macos13.0"
REBUILD_WATCHER=1

if [[ "${1:-}" == "--app-only" ]]; then
  REBUILD_WATCHER=0
fi

mkdir -p "$SUPPORT/Sounds/Built-in" "$AGENTS"
cp "$DIR"/sounds/builtin/*.wav "$SUPPORT/Sounds/Built-in/"
if [[ ! -f "$SUPPORT/config.json" ]]; then
  printf '{"enabled":true,"sound":"Built-in/Pling.wav","volume":0.8,"shuffle":false}\n' > "$SUPPORT/config.json"
fi

if (( REBUILD_WATCHER )) || [[ ! -x "$WATCHER" ]]; then
  echo "Building the background watcher…"
  swiftc -O -target "$TARGET" "$DIR/watcher/main.swift" "$DIR/shared/Config.swift" -o "$WATCHER"
  codesign --force --sign - --identifier app.pling.watcher "$WATCHER"
fi

echo "Building Pling.app…"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library -target "$TARGET" "$DIR/app/PlingApp.swift" "$DIR/shared/Config.swift" -o "$APP/Contents/MacOS/Pling"
cp "$DIR/assets/Pling.icns" "$APP/Contents/Resources/Pling.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>app.pling.menu</string>
  <key>CFBundleName</key><string>Pling</string>
  <key>CFBundleExecutable</key><string>Pling</string>
  <key>CFBundleIconFile</key><string>Pling</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>CFBundleShortVersionString</key><string>2.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"

agent() {
  local label="$1" program="$2" keepalive="$3" argument="${4:-}"
  cat > "$AGENTS/$label.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$program</string>${argument:+<string>$argument</string>}</array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><$keepalive/>
  <key>ThrottleInterval</key><integer>30</integer>
</dict>
</plist>
PLIST
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$AGENTS/$label.plist"
}

agent app.pling.watcher "$WATCHER" true
agent app.pling.menu "$APP/Contents/MacOS/Pling" false --login

echo "Installed. Open Pling from Applications, or click its icon in the menu bar."
if (( REBUILD_WATCHER )); then
  echo "The watcher was rebuilt: allow pling-watcher in System Settings > Privacy & Security > Accessibility."
fi
