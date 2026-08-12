#!/bin/bash
# Shared helpers for claude-warmup (no machine-specific hardcodes).

# Resolve the interactive user's home even when launched as root (LaunchDaemon).
resolve_user_home() {
  if [[ -n "${CLAUDE_WARMUP_HOME:-}" ]]; then
    printf '%s\n' "$CLAUDE_WARMUP_HOME"
    return
  fi
  if [[ -n "${CLAUDE_WARMUP_DIR:-}" ]]; then
    # DIR is typically $HOME/.claude-warmup
    printf '%s\n' "$(dirname "$CLAUDE_WARMUP_DIR")"
    return
  fi
  if [[ "$(id -u)" -eq 0 ]]; then
    local console_user
    console_user=$(stat -f '%Su' /dev/console 2>/dev/null || true)
    if [[ -n "$console_user" && "$console_user" != "root" && "$console_user" != "loginwindow" ]]; then
      local home
      home=$(dscl . -read "/Users/$console_user" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
      if [[ -n "$home" && -d "$home" ]]; then
        printf '%s\n' "$home"
        return
      fi
    fi
    # Fallback: SUDO_USER when installed via sudo
    if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
      local home
      home=$(dscl . -read "/Users/$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
      if [[ -n "$home" && -d "$home" ]]; then
        printf '%s\n' "$home"
        return
      fi
      if [[ -d "/Users/$SUDO_USER" ]]; then
        printf '%s\n' "/Users/$SUDO_USER"
        return
      fi
    fi
  fi
  if [[ -n "${HOME:-}" && "$HOME" != "/var/root" && "$HOME" != "/" ]]; then
    printf '%s\n' "$HOME"
    return
  fi
  printf '%s\n' "$(eval echo "~$(id -un)")"
}

resolve_user_name() {
  if [[ -n "${CLAUDE_WARMUP_USER:-}" ]]; then
    printf '%s\n' "$CLAUDE_WARMUP_USER"
    return
  fi
  if [[ "$(id -u)" -eq 0 ]]; then
    if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
      printf '%s\n' "$SUDO_USER"
      return
    fi
    local console_user
    console_user=$(stat -f '%Su' /dev/console 2>/dev/null || true)
    if [[ -n "$console_user" && "$console_user" != "root" && "$console_user" != "loginwindow" ]]; then
      printf '%s\n' "$console_user"
      return
    fi
  fi
  id -un
}

# Render a plist template: replace __HOME__ and __USER__
render_plist_template() {
  local src="$1"
  local dest="$2"
  local home="$3"
  local user="$4"
  sed -e "s|__HOME__|${home}|g" -e "s|__USER__|${user}|g" "$src" > "$dest"
}
