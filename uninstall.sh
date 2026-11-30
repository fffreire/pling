#!/bin/zsh
LABEL="app.pling.watcher"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Library/Application Support/Pling"
echo "Removed. Log left at ~/Library/Logs/Pling.log"
