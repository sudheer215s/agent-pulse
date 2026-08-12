#!/bin/bash
# Install Claude warmup for the *current* user (paths generated locally, not stored in git).
#
# Usage (from repo root or anywhere):
#   ./scripts/install.sh
#   sudo ./scripts/install.sh --with-wake-daemon   # also install root wake scheduler

set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

WITH_WAKE_DAEMON=0
for arg in "$@"; do
  case "$arg" in
    --with-wake-daemon) WITH_WAKE_DAEMON=1 ;;
    -h|--help)
      echo "Usage: $0 [--with-wake-daemon]"
      exit 0
      ;;
  esac
done

# When run under sudo, install for the invoking user, not root.
if [[ "$(id -u)" -eq 0 && -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
  export CLAUDE_WARMUP_USER="$SUDO_USER"
  export CLAUDE_WARMUP_HOME
  CLAUDE_WARMUP_HOME=$(dscl . -read "/Users/$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
  [[ -z "${CLAUDE_WARMUP_HOME:-}" ]] && CLAUDE_WARMUP_HOME="/Users/$SUDO_USER"
fi

USER_HOME="$(resolve_user_home)"
USER_NAME="$(resolve_user_name)"
RUNTIME="$USER_HOME/.claude-warmup"
WORKSPACE="$RUNTIME/workspace"
LAUNCH_AGENTS="$USER_HOME/Library/LaunchAgents"
TEMPLATES="$REPO_DIR/launchd/templates"
GENERATED="$RUNTIME/generated"

echo "Installing claude-warmup for user=${USER_NAME} home=${USER_HOME}"
echo "Runtime: $RUNTIME"

mkdir -p "$RUNTIME" "$WORKSPACE" "$LAUNCH_AGENTS" "$GENERATED"

# Scripts + helpers
cp -p "$SCRIPT_DIR/warmup.sh" "$SCRIPT_DIR/schedule-wakes.sh" \
      "$SCRIPT_DIR/install-wakes-daemon.sh" "$SCRIPT_DIR/lib.sh" \
      "$SCRIPT_DIR/install.sh" \
      "$RUNTIME/"
chmod +x "$RUNTIME"/*.sh

# Workspace CLAUDE.md
if [[ -f "$SCRIPT_DIR/workspace-template/CLAUDE.md" ]]; then
  cp -p "$SCRIPT_DIR/workspace-template/CLAUDE.md" "$WORKSPACE/CLAUDE.md"
elif [[ ! -f "$WORKSPACE/CLAUDE.md" ]]; then
  cat > "$WORKSPACE/CLAUDE.md" << 'EOF'
# Warmup workspace

Isolated sandbox for scheduled Claude warmup pings only.
Do not explore the filesystem. Answer the user message briefly.
EOF
fi

# Render plists for this machine only (not committed)
for name in com.claude.warmup com.claude.warmup.catchup com.claude.warmup.wakes; do
  tpl="$TEMPLATES/${name}.plist.template"
  if [[ ! -f "$tpl" ]]; then
    echo "Missing template: $tpl" >&2
    exit 1
  fi
  out="$GENERATED/${name}.plist"
  render_plist_template "$tpl" "$out" "$USER_HOME" "$USER_NAME"
done

# Also keep wakes template output where install-wakes-daemon expects it
cp -p "$GENERATED/com.claude.warmup.wakes.plist" "$RUNTIME/com.claude.warmup.wakes.plist"

# Install user LaunchAgents
uid=$(id -u "$USER_NAME" 2>/dev/null || id -u)
for name in com.claude.warmup com.claude.warmup.catchup; do
  dest="$LAUNCH_AGENTS/${name}.plist"
  cp -p "$GENERATED/${name}.plist" "$dest"
  if [[ "$(id -u)" -eq 0 ]]; then
    chown "$USER_NAME:staff" "$dest" 2>/dev/null || true
  fi
  launchctl bootout "gui/${uid}/${name}" 2>/dev/null || true
  if [[ "$(id -u)" -eq 0 ]]; then
    # bootstrap as user domain when possible
    sudo -u "$USER_NAME" launchctl bootstrap "gui/${uid}" "$dest" 2>/dev/null \
      || launchctl bootstrap "gui/${uid}" "$dest" 2>/dev/null \
      || true
  else
    launchctl bootstrap "gui/${uid}" "$dest" 2>/dev/null || true
  fi
  echo "Installed LaunchAgent: $name"
done

# Disable old user-level wakes agent if present
old_wakes="$LAUNCH_AGENTS/com.claude.warmup.wakes.plist"
if [[ -f "$old_wakes" ]]; then
  launchctl bootout "gui/${uid}/com.claude.warmup.wakes" 2>/dev/null || true
  mv "$old_wakes" "${old_wakes}.disabled" 2>/dev/null || true
fi

echo ""
echo "User agents installed."
echo "Manual test: $RUNTIME/warmup.sh manual"
echo "Status:      cat $RUNTIME/last-status"

if [[ "$WITH_WAKE_DAEMON" -eq 1 ]]; then
  if [[ "$(id -u)" -ne 0 ]]; then
    echo ""
    echo "Wake daemon needs root. Run:"
    echo "  sudo $RUNTIME/install-wakes-daemon.sh"
    exit 0
  fi
  /bin/bash "$RUNTIME/install-wakes-daemon.sh"
else
  echo ""
  echo "Optional (wake Mac from sleep before slots):"
  echo "  sudo $RUNTIME/install-wakes-daemon.sh"
fi
