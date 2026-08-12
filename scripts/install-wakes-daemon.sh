#!/bin/bash
# Install daily root LaunchDaemon for Claude warmup wake scheduling.
# Paths are resolved for the installing user (no hardcoded username).
#
#   sudo ~/.claude-warmup/install-wakes-daemon.sh
#   sudo ./scripts/install-wakes-daemon.sh   # from repo, after install.sh or with SUDO_USER

set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/lib.sh" ]]; then
  # shellcheck disable=SC1091
  source "$SCRIPT_DIR/lib.sh"
elif [[ -f "$(cd "$SCRIPT_DIR/.." && pwd)/scripts/lib.sh" ]]; then
  # shellcheck disable=SC1091
  source "$(cd "$SCRIPT_DIR/.." && pwd)/scripts/lib.sh"
else
  echo "Missing lib.sh" >&2
  exit 1
fi

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run with sudo:"
  echo "  sudo $0"
  exit 1
fi

# Prefer the user who invoked sudo
if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
  export CLAUDE_WARMUP_USER="$SUDO_USER"
  home=$(dscl . -read "/Users/$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
  export CLAUDE_WARMUP_HOME="${home:-/Users/$SUDO_USER}"
fi

USER_HOME="$(resolve_user_home)"
USER_NAME="$(resolve_user_name)"
RUNTIME="$USER_HOME/.claude-warmup"
LABEL="com.claude.warmup.wakes"
DST_PLIST="/Library/LaunchDaemons/${LABEL}.plist"
SRC_PLIST="$RUNTIME/com.claude.warmup.wakes.plist"
GENERATED="$RUNTIME/generated/${LABEL}.plist"
SCRIPT="$RUNTIME/schedule-wakes.sh"
USER_AGENT_PLIST="$USER_HOME/Library/LaunchAgents/${LABEL}.plist"

# If runtime missing, try render from repo templates next to this script
if [[ ! -f "$SRC_PLIST" && ! -f "$GENERATED" ]]; then
  REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
  TPL="$REPO_DIR/launchd/templates/${LABEL}.plist.template"
  if [[ -f "$TPL" ]]; then
    mkdir -p "$RUNTIME/generated"
    render_plist_template "$TPL" "$RUNTIME/generated/${LABEL}.plist" "$USER_HOME" "$USER_NAME"
    cp -p "$RUNTIME/generated/${LABEL}.plist" "$SRC_PLIST"
  fi
fi

if [[ -f "$GENERATED" && ! -f "$SRC_PLIST" ]]; then
  cp -p "$GENERATED" "$SRC_PLIST"
fi

if [[ ! -f "$SRC_PLIST" ]]; then
  echo "Missing $SRC_PLIST"
  echo "Run first (as your user): ./scripts/install.sh"
  exit 1
fi

if [[ ! -x "$SCRIPT" ]]; then
  if [[ -f "$SCRIPT_DIR/schedule-wakes.sh" ]]; then
    cp -p "$SCRIPT_DIR/schedule-wakes.sh" "$SCRIPT_DIR/lib.sh" "$RUNTIME/" 2>/dev/null || true
    chmod +x "$RUNTIME"/*.sh 2>/dev/null || true
  fi
fi
chmod +x "$SCRIPT" 2>/dev/null || true

# Remove failing user-level agent
if [[ -f "$USER_AGENT_PLIST" ]]; then
  uid=$(id -u "$USER_NAME" 2>/dev/null || true)
  if [[ -n "${uid:-}" ]]; then
    launchctl bootout "gui/${uid}/${LABEL}" 2>/dev/null || true
  fi
  mv "$USER_AGENT_PLIST" "${USER_AGENT_PLIST}.disabled" 2>/dev/null || true
  echo "Disabled user LaunchAgent (was failing without root)."
fi

cp "$SRC_PLIST" "$DST_PLIST"
chown root:wheel "$DST_PLIST"
chmod 644 "$DST_PLIST"

launchctl bootout "system/${LABEL}" 2>/dev/null || true
launchctl bootstrap system "$DST_PLIST"
launchctl enable "system/${LABEL}" 2>/dev/null || true
launchctl kickstart -k "system/${LABEL}" 2>/dev/null || true

echo ""
echo "Installed daily daemon: $LABEL"
echo "  • User: $USER_NAME"
echo "  • Runtime: $RUNTIME"
echo "  • Runs at load/boot and every day at 07:00"
echo ""
echo "Running schedule now..."
export CLAUDE_WARMUP_DIR="$RUNTIME"
export CLAUDE_WARMUP_HOME="$USER_HOME"
export CLAUDE_WARMUP_USER="$USER_NAME"
/bin/bash "$SCRIPT" || true

echo ""
echo "Verify with:"
echo "  pmset -g sched"
echo "  launchctl print system/${LABEL} | head -40"
echo "  tail -20 $RUNTIME/warmup.log"
