#!/bin/zsh
for label in app.pling.watcher app.pling.menu; do
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null
  rm -f "$HOME/Library/LaunchAgents/$label.plist"
done
rm -rf /Applications/Pling.app "$HOME/Library/Application Support/Pling"
echo "Removed Pling. Also remove pling-watcher from System Settings > Privacy & Security > Accessibility."
