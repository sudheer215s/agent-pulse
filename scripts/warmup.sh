#!/bin/bash
# Claude warmup — reliability layer
#
# Triggers:
#   scheduled  — fixed daily calendar slots (always attempt)
#   catchup    — login / periodic / wake-ish: only if last SUCCESS is too old
#   manual     — force a full slot now
#
# Per slot:
#   Attempt 1: immediate
#   Retry 1: after 5 min
#   Retry 2: after 15 min
#   Retry 3: after 30 min
#   Final failure → macOS notification + sound
#
# Contract (soft awake + scheduled wake + safe re-sleep):
#   pmset wakes the Mac ~2 min before each slot (see schedule-wakes.sh).
#   During a slot, idle sleep is blocked via caffeinate.
#   After scheduled/catchup slots: if display is off AND idle >= N sec,
#   issue pmset sleepnow; otherwise leave the machine alone (natural sleep).
#   Manual trigger never forces sleep.
#   Catch-up covers gaps if a wake/slot was still missed.

set -u

# launchd gives a minimal PATH; ensure Homebrew + system tools are visible
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export HOME="${HOME:-/Users/<user>}"

DIR="$HOME/.claude-warmup"
# Isolated CWD for Claude so it never treats / or ~ as the project root.
# (launchd default cwd is / → macOS prompts for App Data, iCloud, volumes, etc.)
WORKSPACE="$DIR/workspace"
LOG="$DIR/warmup.log"
STATUS="$DIR/last-status"
LAST_SUCCESS="$DIR/last-success"
LOCK="$DIR/warmup.lock"
CLAUDE="/opt/homebrew/bin/claude"
MODEL="claude-haiku-4-5"
ATTEMPT_TIMEOUT_SEC=120

# Backoff before each retry (seconds): 5m, 15m, 30m
BACKOFF_SECS=(300 900 1800)
MAX_ATTEMPTS=4  # 1 immediate + 3 retries

# Catch-up policy
CATCHUP_MAX_AGE_SEC=$((8 * 3600))   # run catch-up if last SUCCESS older than 8h
CATCHUP_MIN_INTERVAL_SEC=3600       # don't start another catch-up within 1h
CATCHUP_STAMP="$DIR/last-catchup-start"

# Safe re-sleep after a real slot (scheduled/catchup only — never manual).
# Only sleeps if: display is off AND HID idle >= N seconds, continuously
# observed without user activity. Aborts immediately if you use the Mac.
RESLEEP_ENABLED=1
RESLEEP_MIN_IDLE_SEC=60             # require this many idle seconds
RESLEEP_MAX_WAIT_SEC=180            # give up waiting after this (let natural sleep win)
RESLEEP_POLL_SEC=10                 # how often to re-check

MESSAGES=(
  "Hi! How are you doing today?"
  "Hey, what's the weather like today?"
  "Hi there! Any fun facts to share?"
  "Hello! What's a good productivity tip for today?"
  "Hey! Tell me something interesting."
  "Hi, how's your day going?"
  "Hello there! What's a quick tip for staying focused?"
  "Hey, what's a random piece of trivia?"
  "Hi! What's something cool happening in tech today?"
  "Hello! Any good book recommendations?"
)

ts() { date '+%Y-%m-%d %H:%M:%S'; }
now_epoch() { date +%s; }

log() {
  echo "[$(ts)] $*" >> "$LOG"
}

write_status() {
  local result="$1"
  local attempts="$2"
  local reason="$3"
  local trigger="$4"
  printf 'LAST=%s time=%s attempts=%s reason=%s trigger=%s\n' \
    "$result" "$(ts)" "$attempts" "$reason" "$trigger" > "$STATUS"
}

mark_success() {
  printf '%s\n' "$(now_epoch)" > "$LAST_SUCCESS"
}

last_success_age_sec() {
  if [[ ! -f "$LAST_SUCCESS" ]]; then
    echo 999999999
    return
  fi
  local then
  then=$(cat "$LAST_SUCCESS" 2>/dev/null || echo 0)
  if [[ -z "$then" || "$then" -eq 0 ]]; then
    echo 999999999
    return
  fi
  echo $(( $(now_epoch) - then ))
}

alert_failure() {
  local attempts="$1"
  local reason="$2"
  local trigger="$3"
  local msg="Claude warmup FAILED (${trigger}) after ${attempts} attempts: ${reason}"
  log "ALERT: $msg"
  /usr/bin/osascript -e "display notification \"${msg//\"/\\\"}\" with title \"Claude warmup\" sound name \"Basso\"" 2>/dev/null || true
}

# Prevent idle sleep for this process tree while a slot is active (soft contract).
CAFF_PID=""
USE_MKDIR_LOCK=0

start_caffeinate() {
  if [[ -x /usr/bin/caffeinate ]]; then
    /usr/bin/caffeinate -i -w $$ &
    CAFF_PID=$!
    log "caffeinate on (pid=${CAFF_PID}) — blocking idle sleep for this slot"
  else
    CAFF_PID=""
    log "caffeinate missing — cannot block idle sleep"
  fi
}

stop_caffeinate() {
  if [[ -n "${CAFF_PID:-}" ]]; then
    kill "$CAFF_PID" 2>/dev/null || true
    CAFF_PID=""
  fi
}

# --- safe re-sleep helpers ---------------------------------------------------

# Seconds since last keyboard/mouse/trackpad activity (0 if unknown).
hid_idle_seconds() {
  local ns
  ns=$(ioreg -c IOHIDSystem 2>/dev/null \
    | awk -F'=' '/HIDIdleTime/ { gsub(/[^0-9]/, "", $2); print $2; exit }')
  if [[ -z "${ns:-}" || "$ns" -eq 0 ]]; then
    echo 0
    return
  fi
  echo $((ns / 1000000000))
}

# True (0) only if the built-in/active display looks off.
# On Apple Silicon, IODisplayWrangler no longer exposes a reliable power key;
# powerd's "Prevent sleep while display is on" is the practical signal.
display_is_asleep() {
  local asserts state

  asserts=$(pmset -g assertions 2>/dev/null || true)

  # If powerd says the display is on, refuse forced sleep.
  if printf '%s' "$asserts" | grep -Fq 'Prevent sleep while display is on'; then
    return 1
  fi

  # Extra belt: PreventUserIdleDisplaySleep held by apps often means a screen session.
  if printf '%s' "$asserts" | awk '/^[[:space:]]*PreventUserIdleDisplaySleep[[:space:]]/ { print $2; exit }' \
    | grep -q 1; then
    return 1
  fi

  # Optional: older macOS may still expose CurrentPowerState on some nodes.
  state=$(ioreg -l 2>/dev/null \
    | awk -F'CurrentPowerState"=' '/IODisplayWrangler/ { next } /IOPowerManagement/ && /CurrentPowerState/ {
        # fall through — too noisy; skip bulk parse
      }' )
  # Prefer a tight grep of MobileFramebuffer if present (0 = off).
  state=$(ioreg -r -c IOMobileFramebuffer 2>/dev/null \
    | tr ',' '\n' \
    | awk -F'=' '/CurrentPowerState/ { gsub(/[^0-9]/, "", $2); print $2; exit }')
  if [[ -n "${state:-}" && "$state" -ne 0 ]]; then
    return 1
  fi

  # No "display on" signals → treat as asleep/off for resleep purposes.
  return 0
}

# True if pmset reports UserIsActive assertion set.
user_is_active() {
  local v
  v=$(pmset -g assertions 2>/dev/null \
    | awk '/^[[:space:]]*UserIsActive[[:space:]]/ { print $2; exit }')
  [[ "${v:-0}" == "1" ]]
}

# True only for *hard* system-sleep blocks (not normal idle-sleep noise like
# sharingd/Handoff, which would otherwise block re-sleep forever).
hard_system_sleep_blockers() {
  pmset -g assertions 2>/dev/null \
    | awk '
      /PreventSystemSleep/ && /pid / {
        if ($0 !~ /powerd/ && $0 !~ /caffeinate/) print
      }
    ' | grep -q .
}

# After a scheduled/catchup slot: if the machine looks unused, put it back to sleep.
# Never forced if you are at the keyboard or the display is on.
maybe_resleep_after_slot() {
  local trigger="$1"
  local waited=0 idle disp_ok

  if [[ "${RESLEEP_ENABLED}" -ne 1 ]]; then
    log "resleep skip: disabled"
    return 0
  fi

  # Manual runs mean a human is driving — never yank the machine to sleep.
  if [[ "$trigger" == "manual" ]]; then
    log "resleep skip: trigger=manual"
    return 0
  fi

  # Ensure our own wake lock is gone before judging idle.
  stop_caffeinate

  log "resleep watch: need display_off + idle>=${RESLEEP_MIN_IDLE_SEC}s (max_wait=${RESLEEP_MAX_WAIT_SEC}s)"

  while (( waited <= RESLEEP_MAX_WAIT_SEC )); do
    idle=$(hid_idle_seconds)

    if user_is_active; then
      log "resleep abort: UserIsActive (idle_sec=${idle})"
      return 0
    fi

    if (( idle < RESLEEP_MIN_IDLE_SEC / 2 )) && (( waited > 0 )); then
      # Sudden activity reset — human is here
      if (( idle < 5 )); then
        log "resleep abort: recent input (idle_sec=${idle})"
        return 0
      fi
    fi

    if ! display_is_asleep; then
      log "resleep abort: display is on (idle_sec=${idle})"
      return 0
    fi

    if hard_system_sleep_blockers; then
      log "resleep abort: PreventSystemSleep held by another process"
      return 0
    fi

    if (( idle >= RESLEEP_MIN_IDLE_SEC )); then
      log "resleep OK: display_off idle_sec=${idle} — pmset sleepnow"
      if /usr/bin/pmset sleepnow 2>>"$LOG"; then
        log "resleep issued sleepnow"
      else
        # May need privileges on some builds; natural idle sleep still applies.
        log "resleep sleepnow failed (natural sleep still applies)"
      fi
      return 0
    fi

    sleep "$RESLEEP_POLL_SEC"
    waited=$((waited + RESLEEP_POLL_SEC))
  done

  log "resleep give up: conditions not met within ${RESLEEP_MAX_WAIT_SEC}s (idle_sec=$(hid_idle_seconds)) — natural sleep applies"
  return 0
}

release_lock() {
  if [[ "${USE_MKDIR_LOCK}" -eq 1 ]]; then
    rm -rf "$LOCK.d"
  fi
  # flock path: fd 9 closes on process exit automatically
}

cleanup_all() {
  stop_caffeinate
  release_lock
}

# Single-flight lock: only one warmup slot at a time.
acquire_lock() {
  local trigger="$1"
  exec 9>"$LOCK"
  if ! flock -n 9; then
    log "SKIP trigger=${trigger} reason=already_running"
    return 1
  fi
  printf 'pid=%s trigger=%s started=%s\n' "$$" "$trigger" "$(ts)" >&9
  return 0
}

# Run claude with wall-clock timeout; write stdout+stderr to outfile.
# Polling loop (no background watcher) so callers never hang waiting on jobs.
# Sets global RUN_RC to process exit code, or 124 on timeout.
run_claude_timeout() {
  local secs="$1"
  local outfile="$2"
  shift 2
  local pid elapsed=0 rc

  : > "$outfile"
  "$@" >"$outfile" 2>&1 &
  pid=$!

  while kill -0 "$pid" 2>/dev/null; do
    if (( elapsed >= secs )); then
      kill "$pid" 2>/dev/null || true
      sleep 1
      kill -9 "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      RUN_RC=124
      return 124
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done

  wait "$pid" 2>/dev/null
  rc=$?
  RUN_RC=$rc
  return 0
}

is_success_output() {
  local out="$1"
  local exit_code="$2"

  [[ "$exit_code" -eq 0 ]] || return 1

  local stripped
  stripped=$(printf '%s' "$out" | tr -d '[:space:]')
  [[ -n "$stripped" ]] || return 1

  if printf '%s' "$out" | grep -Eiq \
    'API Error|ENOTFOUND|ECONNREFUSED|ETIMEDOUT|not logged in|authentication|unauthorized|rate limit|overloaded|model .*not found|unable to connect'; then
    return 1
  fi

  return 0
}

classify_failure() {
  local out="$1"
  local exit_code="$2"

  if [[ "$exit_code" -eq 124 ]]; then
    echo "timeout"
    return
  fi
  if [[ ! -x "$CLAUDE" ]]; then
    echo "claude_binary_missing"
    return
  fi
  if printf '%s' "$out" | grep -Eiq 'ENOTFOUND|ECONNREFUSED|ETIMEDOUT|unable to connect|network'; then
    echo "network"
    return
  fi
  if printf '%s' "$out" | grep -Eiq 'not logged in|authentication|unauthorized'; then
    echo "auth"
    return
  fi
  if printf '%s' "$out" | grep -Eiq 'rate limit|overloaded'; then
    echo "rate_limit"
    return
  fi
  if [[ -z "$(printf '%s' "$out" | tr -d '[:space:]')" ]]; then
    echo "empty_reply"
    return
  fi
  if [[ "$exit_code" -ne 0 ]]; then
    echo "exit_${exit_code}"
    return
  fi
  echo "unknown"
}

# Result of last attempt_ping (avoid command-substitution hangs).
ATTEMPT_REASON="not_attempted"

attempt_ping() {
  local attempt_num="$1"
  local msg="$2"
  local out rc reason outfile

  ATTEMPT_REASON="not_attempted"
  log "ATTEMPT ${attempt_num}/${MAX_ATTEMPTS} starting..."

  if [[ ! -x "$CLAUDE" ]]; then
    ATTEMPT_REASON="claude_binary_missing"
    log "ATTEMPT ${attempt_num}/${MAX_ATTEMPTS} FAILED reason=${ATTEMPT_REASON}"
    return 1
  fi

  outfile=$(mktemp "$DIR/attempt.XXXXXX")
  RUN_RC=1
  # Always run Claude from WORKSPACE (not /). dontAsk avoids interactive
  # permission popups for a one-shot chat ping that needs no tools.
  # Do not use a subshell here — RUN_RC must stay in this shell.
  mkdir -p "$WORKSPACE"
  local oldpwd
  oldpwd=$PWD
  cd "$WORKSPACE" || {
    ATTEMPT_REASON="workspace_missing"
    log "ATTEMPT ${attempt_num}/${MAX_ATTEMPTS} FAILED reason=${ATTEMPT_REASON}"
    return 1
  }
  run_claude_timeout "$ATTEMPT_TIMEOUT_SEC" "$outfile" \
    "$CLAUDE" -p "$msg" \
    --model "$MODEL" \
    --permission-mode dontAsk \
    --disable-slash-commands
  rc=${RUN_RC:-1}
  cd "$oldpwd" 2>/dev/null || cd "$DIR" || true
  out=$(cat "$outfile" 2>/dev/null || true)
  rm -f "$outfile"

  if [[ -n "$out" ]]; then
    while IFS= read -r line; do
      [[ -n "$line" ]] && log "  $line"
    done <<< "$out"
  fi

  if is_success_output "$out" "$rc"; then
    ATTEMPT_REASON="ok"
    log "ATTEMPT ${attempt_num}/${MAX_ATTEMPTS} SUCCESS"
    return 0
  fi

  reason=$(classify_failure "$out" "$rc")
  ATTEMPT_REASON="$reason"
  log "ATTEMPT ${attempt_num}/${MAX_ATTEMPTS} FAILED reason=${reason}"
  return 1
}

should_run_catchup() {
  local age interval_ago last_cu

  age=$(last_success_age_sec)
  if (( age < CATCHUP_MAX_AGE_SEC )); then
    log "SKIP trigger=catchup reason=recent_success age_sec=${age} max=${CATCHUP_MAX_AGE_SEC}"
    return 1
  fi

  if [[ -f "$CATCHUP_STAMP" ]]; then
    last_cu=$(cat "$CATCHUP_STAMP" 2>/dev/null || echo 0)
    interval_ago=$(( $(now_epoch) - last_cu ))
    if (( interval_ago < CATCHUP_MIN_INTERVAL_SEC )); then
      log "SKIP trigger=catchup reason=catchup_throttle age_sec=${interval_ago} min=${CATCHUP_MIN_INTERVAL_SEC}"
      return 1
    fi
  fi

  log "CATCHUP owed: last_success_age_sec=${age} (threshold=${CATCHUP_MAX_AGE_SEC})"
  return 0
}

run_slot() {
  local trigger="$1"
  local msg last_reason success i backoff_idx wait_sec

  msg="${MESSAGES[$((RANDOM % ${#MESSAGES[@]}))]}"

  log "==== SLOT START trigger=${trigger} ===="
  log "Message: ${msg}"
  log "Policy: retries=3 backoff=5m/15m/30m catchup_max_age=8h soft_awake=caffeinate"

  start_caffeinate

  last_reason="not_attempted"
  success=0

  for ((i = 1; i <= MAX_ATTEMPTS; i++)); do
    if ((i > 1)); then
      backoff_idx=$((i - 2))
      wait_sec="${BACKOFF_SECS[$backoff_idx]}"
      log "Backoff before retry $((i - 1)): ${wait_sec}s ($((wait_sec / 60)) min)"
      sleep "$wait_sec"
    fi

    attempt_ping "$i" "$msg" || true
    last_reason="$ATTEMPT_REASON"
    if [[ "$last_reason" == "ok" ]]; then
      success=1
      mark_success
      write_status "SUCCESS" "$i" "ok" "$trigger"
      log "==== SLOT END SUCCESS trigger=${trigger} attempts=${i} ===="
      break
    fi
  done

  if [[ "$success" -ne 1 ]]; then
    write_status "FAILED" "$MAX_ATTEMPTS" "$last_reason" "$trigger"
    alert_failure "$MAX_ATTEMPTS" "$last_reason" "$trigger"
    log "==== SLOT END FAILED trigger=${trigger} attempts=${MAX_ATTEMPTS} reason=${last_reason} ===="
  fi

  stop_caffeinate
}

trim_log() {
  local cutoff
  cutoff=$(date -v-7d '+%Y-%m-%d')
  awk -v cutoff="$cutoff" '
    /^\[/ {
      d = substr($0, 2, 10)
      keep = (d >= cutoff)
    }
    keep
  ' "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
}

# --- main ---
mkdir -p "$DIR"
TRIGGER="${1:-scheduled}"

case "$TRIGGER" in
  scheduled|catchup|manual) ;;
  *)
    log "ERROR unknown trigger=${TRIGGER} — use scheduled|catchup|manual"
    exit 2
    ;;
esac

# Prefer flock if present; else portable mkdir lock (typical on macOS).
if command -v flock >/dev/null 2>&1; then
  if ! acquire_lock "$TRIGGER"; then
    exit 0
  fi
  USE_MKDIR_LOCK=0
  trap cleanup_all EXIT
else
  if ! mkdir "$LOCK.d" 2>/dev/null; then
    if [[ -f "$LOCK.d/pid" ]]; then
      oldpid=$(cat "$LOCK.d/pid" 2>/dev/null || echo "")
      if [[ -n "$oldpid" ]] && ! kill -0 "$oldpid" 2>/dev/null; then
        rm -rf "$LOCK.d"
        mkdir "$LOCK.d" 2>/dev/null || { log "SKIP trigger=${TRIGGER} reason=already_running"; exit 0; }
      else
        log "SKIP trigger=${TRIGGER} reason=already_running"
        exit 0
      fi
    else
      log "SKIP trigger=${TRIGGER} reason=already_running"
      exit 0
    fi
  fi
  echo $$ > "$LOCK.d/pid"
  USE_MKDIR_LOCK=1
  trap cleanup_all EXIT
fi

if [[ "$TRIGGER" == "catchup" ]]; then
  if ! should_run_catchup; then
    trim_log
    exit 0
  fi
  printf '%s\n' "$(now_epoch)" > "$CATCHUP_STAMP"
fi

run_slot "$TRIGGER"

# Wake schedule is owned by root LaunchDaemon (daily 07:00 + boot).
# Best-effort refresh here only if we can already run as root (normally skip).
if [[ "$(id -u)" -eq 0 && -x "$DIR/schedule-wakes.sh" ]]; then
  /bin/bash "$DIR/schedule-wakes.sh" >>"$LOG" 2>&1 || true
fi

# Safe re-sleep: only if display off + idle long enough (never on manual).
maybe_resleep_after_slot "$TRIGGER"

trim_log
exit 0
