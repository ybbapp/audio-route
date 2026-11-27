#!/usr/bin/env bash
# Build and install AudioRoute for the current user, then load a LaunchAgent
# so it starts automatically at login.
set -euo pipefail

LABEL="com.ybbapp.audio-route"
SUPPORT="$HOME/Library/Application Support/AudioRoute"
AGENTS="$HOME/Library/LaunchAgents"
BIN="$SUPPORT/AudioRoute"
PLIST="$AGENTS/$LABEL.plist"
DRY_RUN="${DRY_RUN:-0}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"

echo "==> Building AudioRoute"
cd "$ROOT"
swift build -c release

echo "==> Installing to $SUPPORT"
mkdir -p "$SUPPORT"
install -m 0755 "$ROOT/.build/release/AudioRoute" "$BIN"

echo "==> Writing LaunchAgent"
mkdir -p "$AGENTS"
sed -e "s|__AUDIOROUTE_BIN__|$BIN|g" \
    -e "s|__HOME__|$HOME|g" \
    "$ROOT/packaging/$LABEL.plist.in" > "$PLIST"
plutil -lint "$PLIST" >/dev/null

if [ "$DRY_RUN" = "1" ]; then
  echo "DRY_RUN=1: skipping launchctl bootstrap"
  echo "Rendered plist: $PLIST"
  exit 0
fi

echo "==> Loading service"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$PLIST"

sleep 2
echo "==> Status"
"$BIN" status || true
echo
echo "Logs: ~/Library/Logs/audio-route.log"
echo "Uninstall: scripts/uninstall.sh"
