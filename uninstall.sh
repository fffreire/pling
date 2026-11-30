#!/bin/zsh
LABEL="local.pling"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf /Applications/Pling.app
echo "Removed. Log left at ~/Library/Logs/Pling.log"
