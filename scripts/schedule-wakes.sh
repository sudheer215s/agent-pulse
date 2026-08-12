#!/bin/bash
# Schedule macOS power wakes shortly BEFORE each Claude warmup slot.
#
# Wakes at: 08:52, 13:58, 19:04, 00:10  (2 minutes before each slot)
# Covers next 3 days; re-run daily (LaunchDaemon) to keep the window fresh.
#
# Usage:
#   sudo ~/.claude-warmup/schedule-wakes.sh          # schedule (needs root)
#   sudo ~/.claude-warmup/schedule-wakes.sh clear    # clear pmset one-shots
#   sudo ~/.claude-warmup/install-wakes-daemon.sh    # install daily daemon

set -u

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

# Always write into the real user home (LaunchDaemon runs as root → HOME=/var/root).
USER_HOME="/Users/<user>"
DIR="${CLAUDE_WARMUP_DIR:-$USER_HOME/.claude-warmup}"
LOG="$DIR/warmup.log"
DAYS_AHEAD=3

# 2 minutes before each scheduled slot (08:54, 14:00, 19:06, 00:12)
WAKE_TIMES=(
  "08:52:00"
  "13:58:00"
  "19:04:00"
  "00:10:00"
)

ts() { date '+%Y-%m-%d %H:%M:%S'; }
log() {
  mkdir -p "$DIR" 2>/dev/null || true
  echo "[$(ts)] [schedule-wakes] $*" >> "$LOG" 2>/dev/null || true
  echo "[$(ts)] [schedule-wakes] $*"
}

require_root() {
  if [[ "$(id -u)" -ne 0 ]]; then
    echo "This script must run as root so pmset can schedule wakes."
    echo "  sudo $DIR/schedule-wakes.sh ${1:-}"
    echo "Or install the daily daemon:"
    echo "  sudo $DIR/install-wakes-daemon.sh"
    exit 1
  fi
}

# pmset wants: MM/DD/YY HH:MM:SS
pmset_stamp_for() {
  local ymd="$1"  # YYYY-MM-DD
  local hms="$2"  # HH:MM:SS
  local y m d
  y=${ymd%%-*}
  m=${ymd#*-}; m=${m%-*}
  d=${ymd##*-}
  printf '%s/%s/%s %s' "$m" "$d" "${y: -2}" "$hms"
}

clear_our_wakes() {
  require_root clear
  if pmset schedule cancelall 2>&1; then
    log "cleared all pmset scheduled events (cancelall)"
    return 0
  fi
  log "cancelall failed"
  return 1
}

schedule_one() {
  local stamp="$1"
  local out

  # Prefer wakeorpoweron so a fully powered-off Mac also comes up if possible.
  if out=$(pmset schedule wakeorpoweron "$stamp" 2>&1); then
    log "OK wakeorpoweron $stamp"
    return 0
  fi
  if out=$(pmset schedule wake "$stamp" 2>&1); then
    log "OK wake $stamp"
    return 0
  fi

  log "FAIL $stamp — $out"
  return 1
}

schedule_upcoming() {
  local offset ymd stamp now_epoch event_epoch fails=0 oks=0
  require_root

  now_epoch=$(date +%s)
  mkdir -p "$DIR"

  log "schedule_upcoming days=${DAYS_AHEAD} (uid=$(id -u))"

  # Rolling window: clear previous one-shots so they don't pile up.
  if pmset schedule cancelall >/dev/null 2>&1; then
    log "cancelall ok (refresh window)"
  else
    log "cancelall failed — continuing (may get duplicates)"
  fi

  for ((offset = 0; offset < DAYS_AHEAD; offset++)); do
    ymd=$(date -v+"${offset}"d '+%Y-%m-%d')
    for hms in "${WAKE_TIMES[@]}"; do
      stamp=$(pmset_stamp_for "$ymd" "$hms")
      event_epoch=$(date -j -f '%m/%d/%y %H:%M:%S' "$stamp" '+%s' 2>/dev/null || echo 0)
      if [[ "$event_epoch" -gt 0 && "$event_epoch" -le $((now_epoch + 30)) ]]; then
        continue
      fi
      if schedule_one "$stamp"; then
        oks=$((oks + 1))
      else
        fails=$((fails + 1))
      fi
    done
  done

  log "done oks=${oks} fails=${fails}"
  printf '%s\n' "$(date +%s)" > "$DIR/last-wake-schedule"
  # root-created file: make readable/writable by the user for status tools
  chown <user>:staff "$DIR/last-wake-schedule" "$LOG" 2>/dev/null || true
  chmod 644 "$DIR/last-wake-schedule" 2>/dev/null || true

  echo ""
  echo "Current pmset schedule:"
  pmset -g sched 2>/dev/null || true

  if ((oks == 0)); then
    return 1
  fi
  return 0
}

mkdir -p "$DIR"

case "${1:-}" in
  clear|cancel)
    clear_our_wakes
    ;;
  *)
    schedule_upcoming
    ;;
esac
