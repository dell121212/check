#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${CONFIG_FILE:-$ROOT_DIR/config.env}"
TOKEN_FILE="${TOKEN_FILE:-$ROOT_DIR/tokens.txt}"
SAMPLE_CONFIG="$ROOT_DIR/config.env.example"

if [[ ! -f "$CONFIG_FILE" ]]; then
  if [[ -f "$SAMPLE_CONFIG" ]]; then
    cp -n "$SAMPLE_CONFIG" "$CONFIG_FILE"
  fi
  echo "[ERROR] Missing config file: $CONFIG_FILE"
  echo "Please update config.env, then run ./start.sh again."
  exit 1
fi

# shellcheck disable=SC1090
source "$CONFIG_FILE"
if [[ -f "$TOKEN_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$TOKEN_FILE"
fi
# shellcheck disable=SC1091
source "$ROOT_DIR/lib/common.sh"

mkdir -p "$ROOT_DIR/logs" "$ROOT_DIR/.state" "$ROOT_DIR/.secrets"
LOG_FILE="$(resolve_path "${LOG_FILE:-logs/sign.log}")"
mkdir -p "$(dirname "$LOG_FILE")"

exec 200>"$ROOT_DIR/.state/start.lock"
if ! flock -n 200; then
  log_warn "Another launcher instance is running, skip this run."
  exit 0
fi

START_ONCE_PER_DAY="${START_ONCE_PER_DAY:-1}"
START_DAILY_STATE_FILE="$(resolve_path "${START_DAILY_STATE_FILE:-.state/last_start_date}")"
TASK_PRE_MIN_SECONDS="${TASK_PRE_MIN_SECONDS:-0}"
TASK_PRE_MAX_SECONDS="${TASK_PRE_MAX_SECONDS:-0}"
TASK_GAP_MIN_SECONDS="${TASK_GAP_MIN_SECONDS:-0}"
TASK_GAP_MAX_SECONDS="${TASK_GAP_MAX_SECONDS:-0}"

task_spec="${ENABLED_TASKS:-duck lingxi}"
task_spec="${task_spec//,/ }"
read -r -a task_list <<< "$task_spec"

if [[ ${#task_list[@]} -eq 0 ]]; then
  log_error "No task configured. Check ENABLED_TASKS in config.env."
  exit 1
fi

if [[ "$START_ONCE_PER_DAY" == "1" ]]; then
  today="$(date +%F)"
  last_start_date=""
  if [[ -f "$START_DAILY_STATE_FILE" ]]; then
    last_start_date="$(head -n 1 "$START_DAILY_STATE_FILE" 2>/dev/null || true)"
  fi
  if [[ "$last_start_date" == "$today" ]]; then
    log_info "Launcher already started today ($today), skip this run."
    exit 0
  fi
  mkdir -p "$(dirname "$START_DAILY_STATE_FILE")"
  printf '%s\n' "$today" > "$START_DAILY_STATE_FILE"
fi

log_info "Launcher started. tasks=$task_spec"
random_sleep "${GLOBAL_STARTUP_JITTER_SECONDS:-0}" "startup jitter"

final_code=0
for task in "${task_list[@]}"; do
  [[ -z "$task" ]] && continue
  task_script="$ROOT_DIR/tasks/${task}.sh"

  if [[ ! -x "$task_script" ]]; then
    log_error "Task script missing or not executable: $task_script"
    final_code=1
    continue
  fi

  human_sleep_range "$TASK_PRE_MIN_SECONDS" "$TASK_PRE_MAX_SECONDS" "human pre-task delay ($task)"
  log_info "Run task: $task"
  if "$task_script"; then
    log_info "Task finished: $task"
  else
    code=$?
    log_error "Task failed: $task (exit=$code)"
    final_code=1
  fi

  human_sleep_range "$TASK_GAP_MIN_SECONDS" "$TASK_GAP_MAX_SECONDS" "human task gap"
done

if [[ "$final_code" -eq 0 ]]; then
  notify "Sign Tasks" "All tasks completed."
else
  notify "Sign Tasks" "Some tasks failed. Check logs."
fi

log_info "Launcher done. exit=$final_code"
exit "$final_code"
