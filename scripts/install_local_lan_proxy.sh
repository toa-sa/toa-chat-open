#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOST="${TOA_LAN_HOST:-auto}"
PORT="${TOA_LAN_PORT:-49374}"
TARGET_PORT="${TOA_TARGET_PORT:-49374}"
LABEL="sa.toa.chat.localproxy"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/TOAChatLocalProxy.log"
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/python3</string>
    <string>$ROOT/scripts/local_lan_proxy.py</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>TOA_LAN_HOST</key><string>$HOST</string>
    <key>TOA_LAN_PORT</key><string>$PORT</string>
    <key>TOA_TARGET_HOST</key><string>127.0.0.1</string>
    <key>TOA_TARGET_PORT</key><string>$TARGET_PORT</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
PL
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
sleep 1
echo "local proxy installed: auto LAN address:$PORT -> 127.0.0.1:$TARGET_PORT"
