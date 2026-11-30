#!/bin/zsh
set -euo pipefail

BIN="$HOME/Library/Application Support/Pling/pling-watcher"
DIR="${0:A:h}"

mkdir -p "${BIN:h}"
swiftc -O "$DIR/main.swift" -o "$BIN"
codesign --force --sign - --identifier app.pling.watcher "$BIN"

"$DIR/set-sound.sh" "${1:-/System/Library/Sounds/Glass.aiff}"
echo "Installed $BIN"
echo "Log: ~/Library/Logs/Pling.log"
