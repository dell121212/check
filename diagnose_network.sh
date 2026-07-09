#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${CONFIG_FILE:-$ROOT_DIR/config.env}"

if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
fi

duck_url="${DUCK_CHECKIN_URL:-https://duckcoding.com/api/user/checkin}"
lingxi_url="${LINGXI_CHECKIN_URL:-https://www.lingxisuxie.com/api/check-in}"

targets=("$duck_url" "$lingxi_url")
if [[ $# -gt 0 ]]; then
  targets=("$@")
fi

print_title() {
  local text="$1"
  printf '\n========== %s ==========\n' "$text"
}

print_proxy_env() {
  print_title "Proxy Environment"
  local key value
  for key in http_proxy https_proxy all_proxy no_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY; do
    value="${!key-}"
    if [[ -n "$value" ]]; then
      printf '%-12s = %s\n' "$key" "$value"
    fi
  done
}

extract_host() {
  local raw="$1"
  if [[ "$raw" == http://* || "$raw" == https://* ]]; then
    raw="${raw#*://}"
  fi
  raw="${raw%%/*}"
  raw="${raw%%:*}"
  printf '%s' "$raw"
}

dns_probe() {
  local host="$1"
  local ok=1

  print_title "DNS Probe: $host"

  echo "- getent:"
  if getent ahosts "$host" | head -n 3; then
    ok=0
  else
    echo "  getent failed"
  fi

  echo "- nslookup:"
  nslookup "$host" 2>&1 | sed -n '1,12p' || true

  echo "- dig +short:"
  dig +time=3 +tries=1 +short "$host" || true

  echo "- host:"
  host "$host" 2>&1 || true

  echo "- python socket:"
  python3 - "$host" <<'PY' || true
import socket, sys
host = sys.argv[1]
try:
    infos = socket.getaddrinfo(host, None)
    addrs = sorted({item[4][0] for item in infos})
    print(" ", ", ".join(addrs[:6]))
except Exception as exc:
    print(" ", f"failed: {exc}")
PY

  return "$ok"
}

curl_probe() {
  local mode="$1"
  local url="$2"
  local -a args=()

  if [[ "$mode" == "direct" ]]; then
    args=(--noproxy "*")
  fi

  echo "- curl $mode: $url"
  curl -sS "${args[@]}" -o /dev/null \
    --connect-timeout 10 \
    --max-time 20 \
    -w "  http=%{http_code} ip=%{remote_ip} dns=%{time_namelookup}s connect=%{time_connect}s tls=%{time_appconnect}s total=%{time_total}s\n" \
    "$url"
}

main() {
  local dns_fail=0
  local curl_direct_fail=0
  local has_proxy=0
  local url host

  print_proxy_env

  if [[ -n "${http_proxy-}${https_proxy-}${all_proxy-}${HTTP_PROXY-}${HTTPS_PROXY-}${ALL_PROXY-}" ]]; then
    has_proxy=1
  fi

  print_title "Resolver Config"
  sed -n '1,40p' /etc/resolv.conf || true

  for url in "${targets[@]}"; do
    host="$(extract_host "$url")"
    if ! dns_probe "$host"; then
      dns_fail=$((dns_fail + 1))
    fi

    print_title "HTTP Probe: $url"
    if ! curl_probe "direct" "$url"; then
      echo "  direct curl failed"
      curl_direct_fail=$((curl_direct_fail + 1))
    fi

    if (( has_proxy == 1 )); then
      if ! curl_probe "env-proxy" "$url"; then
        echo "  env-proxy curl failed"
      fi
    else
      echo "- curl env-proxy: skipped (no proxy env found)"
    fi
  done

  print_title "Summary"
  echo "dns_fail=$dns_fail"
  echo "direct_http_fail=$curl_direct_fail"
  echo "targets=${#targets[@]}"

  if (( dns_fail > 0 || curl_direct_fail > 0 )); then
    exit 1
  fi
}

main "$@"
