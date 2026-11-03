#!/bin/bash
# Stop the widget and move its LaunchAgent to the Trash. History in ~/Library/Application Support/speedwidget stays.
set -euo pipefail
for LABEL in io.github.franzenzenhofer.speedwidget com.franz.speedwidget; do
  PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  if [ -f "$PLIST" ]; then
    mv "$PLIST" "$HOME/.Trash/$LABEL.plist.$(date +%s)"
    echo "removed $LABEL"
  fi
done
