#!/usr/bin/env bash

timestamp() {
  date '+%Y-%m-%d %H:%M:%S'
}

resolve_path() {
  local path="${1:-}"
  if [[ -z "$path" ]]; then
    echo ""
    return 0
  fi
  if [[ "$path" = /* ]]; then
    echo "$path"
  else
    echo "$ROOT_DIR/$path"
  fi
}

log_raw() {
  local level="$1"
  local msg="$2"
  local line
  line="[$(timestamp)] [$level] $msg"
  echo "$line"
  if [[ -n "${LOG_FILE:-}" ]]; then
    printf '%s\n' "$line" >> "$LOG_FILE"
  fi
}

log_info() {
  log_raw "INFO" "$1"
}

log_warn() {
  log_raw "WARN" "$1"
}

log_error() {
  log_raw "ERROR" "$1"
}

notify() {
  local title="${1:-Notice}"
  local body="${2:-}"
  if [[ "${ENABLE_NOTIFY:-1}" != "1" ]]; then
    return 0
  fi
  if command -v notify-send >/dev/null 2>&1; then
    notify-send "$title" "$body" >/dev/null 2>&1 || true
  fi
}

random_sleep() {
  local max_seconds="${1:-0}"
  local reason="${2:-jitter}"
  if ! [[ "$max_seconds" =~ ^[0-9]+$ ]]; then
    return 0
  fi
  if (( max_seconds <= 0 )); then
    return 0
  fi

  local delay=$((RANDOM % (max_seconds + 1)))
  if (( delay == 0 )); then
    return 0
  fi
  log_info "$reason: sleep ${delay}s"
  sleep "$delay"
}

human_sleep_range() {
  local min_seconds="${1:-0}"
  local max_seconds="${2:-0}"
  local reason="${3:-human delay}"

  if ! [[ "$min_seconds" =~ ^[0-9]+$ && "$max_seconds" =~ ^[0-9]+$ ]]; then
    return 0
  fi

  if (( min_seconds < 0 || max_seconds < 0 )); then
    return 0
  fi

  if (( max_seconds < min_seconds )); then
    max_seconds="$min_seconds"
  fi

  local delay="$min_seconds"
  if (( max_seconds > min_seconds )); then
    delay=$((min_seconds + RANDOM % (max_seconds - min_seconds + 1)))
  fi

  if (( delay <= 0 )); then
    return 0
  fi

  log_info "$reason: sleep ${delay}s"
  sleep "$delay"
}

ensure_private_file() {
  local file_path="$1"
  mkdir -p "$(dirname "$file_path")"
  touch "$file_path"
  chmod 600 "$file_path"
}
