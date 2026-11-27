#!/usr/bin/env bash
set -euo pipefail

LABEL="com.ybbapp.audio-route"
SUPPORT="$HOME/Library/Application Support/AudioRoute"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$PLIST"
rm -rf "$SUPPORT"

echo "AudioRoute removed. Logs left in ~/Library/Logs/audio-route*.log"
