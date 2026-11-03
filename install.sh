#!/bin/bash
# Build, then install a LaunchAgent so the widget starts at login and restarts if it dies.
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh
LABEL="io.github.franzenzenhofer.speedwidget"
LEGACY_LABEL="com.franz.speedwidget"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$(pwd)/build/speedwidget</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
EOF
# early versions used another label: unload it and move its plist to the Trash
if [ -f "$HOME/Library/LaunchAgents/$LEGACY_LABEL.plist" ]; then
  launchctl bootout "gui/$(id -u)/$LEGACY_LABEL" 2>/dev/null || true
  mv "$HOME/Library/LaunchAgents/$LEGACY_LABEL.plist" "$HOME/.Trash/$LEGACY_LABEL.plist.$(date +%s)"
fi
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
# bootout is asynchronous: retry bootstrap until the old instance is gone
for attempt in 1 2 3 4 5; do
  launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null && break
  sleep 1
  [ "$attempt" = 5 ] && { echo "bootstrap failed"; exit 1; }
done
echo "installed $PLIST"
