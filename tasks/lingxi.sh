#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_FILE="${CONFIG_FILE:-$ROOT_DIR/config.env}"
TOKEN_FILE="${TOKEN_FILE:-$ROOT_DIR/tokens.txt}"

if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
fi
if [[ -f "$TOKEN_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$TOKEN_FILE"
fi
# shellcheck disable=SC1091
source "$ROOT_DIR/lib/common.sh"

mkdir -p "$ROOT_DIR/logs" "$ROOT_DIR/.state" "$ROOT_DIR/.secrets"
LOG_FILE="$(resolve_path "${LOG_FILE:-logs/sign.log}")"
mkdir -p "$(dirname "$LOG_FILE")"

LINGXI_REQUEST_JITTER_SECONDS="${LINGXI_REQUEST_JITTER_SECONDS:-0}"
LINGXI_PRE_REQUEST_MIN_SECONDS="${LINGXI_PRE_REQUEST_MIN_SECONDS:-0}"
LINGXI_PRE_REQUEST_MAX_SECONDS="${LINGXI_PRE_REQUEST_MAX_SECONDS:-$LINGXI_REQUEST_JITTER_SECONDS}"
LINGXI_POST_ACTION_MIN_SECONDS="${LINGXI_POST_ACTION_MIN_SECONDS:-1}"
LINGXI_POST_ACTION_MAX_SECONDS="${LINGXI_POST_ACTION_MAX_SECONDS:-6}"
LINGXI_PYTHON_BIN="${LINGXI_PYTHON_BIN:-python3}"
LINGXI_CHECKIN_URL="${LINGXI_CHECKIN_URL:-https://www.lingxisuxie.com/api/check-in}"
LINGXI_METHOD="${LINGXI_METHOD:-POST}"
LINGXI_TOKEN="${LINGXI_TOKEN:-}"
LINGXI_TIMEOUT_SECONDS="${LINGXI_TIMEOUT_SECONDS:-10}"
LINGXI_PAYLOAD_JSON="${LINGXI_PAYLOAD_JSON:-}"
LINGXI_BYPASS_PROXY="${LINGXI_BYPASS_PROXY:-1}"
LINGXI_ENCRYPT_REQUEST="${LINGXI_ENCRYPT_REQUEST:-1}"
LINGXI_UUID="${LINGXI_UUID:-}"
LINGXI_APP_VERSION="${LINGXI_APP_VERSION:-1.0.7}"
LINGXI_ORIGIN="${LINGXI_ORIGIN:-https://www.lingxisuxie.com}"
LINGXI_REFERER="${LINGXI_REFERER:-https://www.lingxisuxie.com/}"
LINGXI_USER_AGENT="${LINGXI_USER_AGENT:-Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0}"

if ! command -v "$LINGXI_PYTHON_BIN" >/dev/null 2>&1; then
  log_error "Lingxi task python not found: $LINGXI_PYTHON_BIN"
  exit 1
fi

human_sleep_range "$LINGXI_PRE_REQUEST_MIN_SECONDS" "$LINGXI_PRE_REQUEST_MAX_SECONDS" "lingxi pre-request delay"

export LINGXI_CHECKIN_URL LINGXI_METHOD LINGXI_TOKEN LINGXI_TIMEOUT_SECONDS
export LINGXI_PAYLOAD_JSON LINGXI_BYPASS_PROXY LINGXI_ENCRYPT_REQUEST LINGXI_UUID
export LINGXI_APP_VERSION
export LINGXI_ORIGIN LINGXI_REFERER LINGXI_USER_AGENT

task_code=0
if "$LINGXI_PYTHON_BIN" "$ROOT_DIR/lingxi_signin.py"; then
  task_code=0
else
  task_code=$?
fi

human_sleep_range "$LINGXI_POST_ACTION_MIN_SECONDS" "$LINGXI_POST_ACTION_MAX_SECONDS" "lingxi post-action cooldown"

if [[ "$task_code" -eq 0 ]]; then
  log_info "Lingxi checkin success."
  notify "Lingxi checkin" "success"
  exit 0
else
  log_error "Lingxi checkin failed (exit=$task_code)."
  notify "Lingxi checkin" "failed, check logs"
  exit "$task_code"
fi
