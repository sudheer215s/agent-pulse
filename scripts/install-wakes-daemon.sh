#!/bin/bash
# Install daily root LaunchDaemon for Claude warmup wake scheduling.
# Run once:
#   sudo ~/.claude-warmup/install-wakes-daemon.sh

set -euo pipefail

USER_HOME="/Users/<user>"
SRC_PLIST="$USER_HOME/.claude-warmup/com.claude.warmup.wakes.plist"
DST_PLIST="/Library/LaunchDaemons/com.claude.warmup.wakes.plist"
LABEL="com.claude.warmup.wakes"
SCRIPT="$USER_HOME/.claude-warmup/schedule-wakes.sh"
USER_AGENT_PLIST="$USER_HOME/Library/LaunchAgents/com.claude.warmup.wakes.plist"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run with sudo:"
  echo "  sudo $USER_HOME/.claude-warmup/install-wakes-daemon.sh"
  exit 1
fi

if [[ ! -f "$SRC_PLIST" ]]; then
  echo "Missing $SRC_PLIST"
  exit 1
fi
if [[ ! -x "$SCRIPT" ]]; then
  chmod +x "$SCRIPT"
fi

# Remove failing user-level agent (cannot sudo without password)
if [[ -f "$USER_AGENT_PLIST" ]]; then
  uid=$(id -u <user>)
  launchctl bootout "gui/${uid}/${LABEL}" 2>/dev/null || true
  # Keep a backup then remove so it doesn't fight the daemon
  mv "$USER_AGENT_PLIST" "${USER_AGENT_PLIST}.disabled" 2>/dev/null || true
  echo "Disabled user LaunchAgent (was failing without root)."
fi

cp "$SRC_PLIST" "$DST_PLIST"
chown root:wheel "$DST_PLIST"
chmod 644 "$DST_PLIST"

# Load into system domain
launchctl bootout "system/${LABEL}" 2>/dev/null || true
launchctl bootstrap system "$DST_PLIST"
launchctl enable "system/${LABEL}" 2>/dev/null || true
# Kick once now
launchctl kickstart -k "system/${LABEL}" 2>/dev/null || true

echo ""
echo "Installed daily daemon: $LABEL"
echo "  • Runs at load/boot and every day at 07:00"
echo "  • Script: $SCRIPT"
echo ""
echo "Running schedule now..."
/bin/bash "$SCRIPT" || true

echo ""
echo "Verify with:"
echo "  pmset -g sched"
echo "  launchctl print system/${LABEL} | head -40"
echo "  tail -20 $USER_HOME/.claude-warmup/warmup.log"
