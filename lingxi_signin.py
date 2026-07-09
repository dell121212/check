#!/usr/bin/env python3
import json
import os
import random
import string
import sys
import time

import requests
from cryptography.hazmat.backends import default_backend
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

DEFAULT_CHECKIN_URL = "https://www.lingxisuxie.com/api/check-in"
DEFAULT_REFERER = "https://www.lingxisuxie.com/"
DEFAULT_USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0"
)

USER_AGENTS = [
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36",
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0",
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36",
    "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0",
]

ACCEPT_LANGUAGES = [
    "zh-CN,zh;q=0.9,en;q=0.8",
    "zh-CN,zh;q=0.9",
    "zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7",
]
ENCRYPTION_KEY = b"12345678901234567890123456789012"
ENCRYPTION_IV = b"1234567890123456"


def env_int(name: str, default: int) -> int:
    value = os.getenv(name, "").strip()
    if not value:
        return default
    try:
        return int(value)
    except ValueError:
        print(f"[WARN] Invalid integer for {name}: {value!r}, use {default}")
        return default


def random_sleep(min_seconds: int, max_seconds: int, reason: str) -> None:
    min_seconds = max(min_seconds, 0)
    max_seconds = max(max_seconds, 0)
    if max_seconds < min_seconds:
        max_seconds = min_seconds

    delay = min_seconds
    if max_seconds > min_seconds:
        delay = random.randint(min_seconds, max_seconds)

    if delay <= 0:
        return

    print(f"[INFO] {reason}: sleep {delay}s")
    time.sleep(delay)


def extract_message(json_body: object, fallback: str) -> str:
    if isinstance(json_body, dict):
        for key in ("message", "msg", "error", "detail", "reason"):
            value = json_body.get(key)
            if isinstance(value, str) and value.strip():
                return value.strip()
    return fallback.strip()


def pkcs7_unpad(data: bytes) -> bytes:
    if not data:
        raise ValueError("Empty payload")
    pad_len = data[-1]
    if pad_len <= 0 or pad_len > 16:
        raise ValueError("Invalid PKCS7 padding")
    if data[-pad_len:] != bytes([pad_len]) * pad_len:
        raise ValueError("Invalid PKCS7 bytes")
    return data[:-pad_len]


def pkcs7_pad(data: bytes) -> bytes:
    pad_len = 16 - (len(data) % 16)
    return data + bytes([pad_len]) * pad_len


def aes_cbc_decrypt_base64(cipher_text: str) -> str:
    import base64

    encrypted_bytes = base64.b64decode(cipher_text)
    cipher = Cipher(algorithms.AES(ENCRYPTION_KEY), modes.CBC(ENCRYPTION_IV), backend=default_backend())
    decryptor = cipher.decryptor()
    plain_padded = decryptor.update(encrypted_bytes) + decryptor.finalize()
    plain = pkcs7_unpad(plain_padded)
    return plain.decode("utf-8")


def aes_cbc_encrypt_base64(plain_text: str) -> str:
    import base64

    plain_bytes = plain_text.encode("utf-8")
    plain_padded = pkcs7_pad(plain_bytes)
    cipher = Cipher(algorithms.AES(ENCRYPTION_KEY), modes.CBC(ENCRYPTION_IV), backend=default_backend())
    encryptor = cipher.encryptor()
    encrypted = encryptor.update(plain_padded) + encryptor.finalize()
    return base64.b64encode(encrypted).decode("utf-8")


def looks_success(json_body: object, text: str) -> bool:
    if isinstance(json_body, dict):
        if json_body.get("success") is True or json_body.get("ok") is True:
            return True
        code = json_body.get("code")
        if code in (0, "0", 200, "200"):
            return True

    content = text.lower()
    success_markers = ("success", "already", "签到成功", "已签到")
    failure_markers = ("failed", "error", "unauthorized", "forbidden", "未登录", "失效", "过期")
    return any(marker in content for marker in success_markers) and not any(
        marker in content for marker in failure_markers
    )


def build_headers(token: str) -> dict[str, str]:
    app_version = os.getenv("LINGXI_APP_VERSION", "1.0.7").strip() or "1.0.7"
    origin = os.getenv("LINGXI_ORIGIN", "https://www.lingxisuxie.com").strip() or "https://www.lingxisuxie.com"
    referer = os.getenv("LINGXI_REFERER", DEFAULT_REFERER).strip() or DEFAULT_REFERER
    user_agent = os.getenv("LINGXI_USER_AGENT", "").strip()

    if not user_agent:
        user_agent = random.choice(USER_AGENTS)

    accept_language = random.choice(ACCEPT_LANGUAGES)

    return {
        "accept": "application/json, text/plain, */*",
        "accept-language": accept_language,
        "app-version": app_version,
        "origin": origin,
        "referer": referer,
        "token": token,
        "user-agent": user_agent,
    }


def add_default_query_params(url: str, method: str, uuid: str) -> str:
    from urllib.parse import parse_qsl, urlencode, urlparse, urlunparse

    parsed = urlparse(url)
    query = dict(parse_qsl(parsed.query, keep_blank_values=True))

    if uuid and "uuid" not in query:
        query["uuid"] = uuid
    if method == "GET":
        query["_t"] = str(int(time.time() * 1000))
        query["_r"] = "".join(random.choices(string.ascii_lowercase + string.digits, k=9))

    new_query = urlencode(query, doseq=True)
    return urlunparse(parsed._replace(query=new_query))


def maybe_decrypt_response(response: requests.Response, json_body: object, text_body: str) -> tuple[object, str]:
    encrypted_header = str(response.headers.get("x-encrypted", "")).lower() == "true"
    if not encrypted_header:
        return json_body, text_body

    encrypted_payload = None
    if isinstance(json_body, str):
        encrypted_payload = json_body
    elif isinstance(json_body, dict) and isinstance(json_body.get("encrypted"), str):
        encrypted_payload = json_body["encrypted"]
    elif text_body.startswith('"') and text_body.endswith('"'):
        try:
            loaded = json.loads(text_body)
            if isinstance(loaded, str):
                encrypted_payload = loaded
        except json.JSONDecodeError:
            encrypted_payload = None

    if not encrypted_payload:
        return json_body, text_body

    try:
        decrypted_text = aes_cbc_decrypt_base64(encrypted_payload).strip()
        try:
            decrypted_json = json.loads(decrypted_text)
        except json.JSONDecodeError:
            decrypted_json = None
        return decrypted_json, decrypted_text
    except Exception as exc:
        print(f"[WARN] Failed to decrypt encrypted response: {exc}")
        return json_body, text_body


def is_already_checked(json_body: object, text: str) -> bool:
    if isinstance(json_body, dict):
        message = str(json_body.get("message", "")).strip()
        if any(marker in message for marker in ("已签到", "今日已签到", "重复签到", "already")):
            return True
    content = text.lower()
    return any(marker in content for marker in ("已签到", "今日已签到", "重复签到", "already"))


def check_in() -> int:
    token = os.getenv("LINGXI_TOKEN", "").strip()
    if not token:
        print("[ERROR] Missing LINGXI_TOKEN in environment.")
        return 2

    url = os.getenv("LINGXI_CHECKIN_URL", DEFAULT_CHECKIN_URL).strip() or DEFAULT_CHECKIN_URL
    method = os.getenv("LINGXI_METHOD", "POST").strip().upper() or "POST"
    timeout_seconds = env_int("LINGXI_TIMEOUT_SECONDS", 10)
    bypass_proxy = os.getenv("LINGXI_BYPASS_PROXY", "1").strip() == "1"
    encrypt_request = os.getenv("LINGXI_ENCRYPT_REQUEST", "1").strip() == "1"
    uuid = os.getenv("LINGXI_UUID", "").strip()
    payload_raw = os.getenv("LINGXI_PAYLOAD_JSON", "").strip()

    retry_max = max(env_int("LINGXI_RETRY_MAX", 3), 1)
    retry_base_seconds = max(env_int("LINGXI_RETRY_BASE_SECONDS", 2), 1)
    pre_min_seconds = max(env_int("LINGXI_PRE_REQUEST_MIN_SECONDS", 3), 0)
    pre_max_seconds = max(env_int("LINGXI_PRE_REQUEST_MAX_SECONDS", 15), pre_min_seconds)
    post_min_seconds = max(env_int("LINGXI_POST_ACTION_MIN_SECONDS", 3), 0)
    post_max_seconds = max(env_int("LINGXI_POST_ACTION_MAX_SECONDS", 10), post_min_seconds)

    payload = None
    if payload_raw:
        try:
            payload = json.loads(payload_raw)
        except json.JSONDecodeError as exc:
            print(f"[ERROR] Invalid LINGXI_PAYLOAD_JSON: {exc}")
            return 2

    session = requests.Session()
    if bypass_proxy:
        session.trust_env = False
        print("[INFO] Lingxi check-in uses direct connection (proxy bypass enabled).")

    response_status = 0
    response_text = ""
    json_body = None

    for attempt in range(1, retry_max + 1):
        random_sleep(pre_min_seconds, pre_max_seconds, f"lingxi pre-request delay (attempt {attempt})")

        headers = build_headers(token)
        url_with_params = add_default_query_params(url, method, uuid)

        print(f"[INFO] Start Lingxi check-in request (attempt {attempt}/{retry_max})...")

        try:
            if method == "GET":
                params = payload if isinstance(payload, dict) else None
                response = session.get(url_with_params, headers=headers, params=params, timeout=timeout_seconds)
            else:
                request_json = payload
                if request_json is not None and encrypt_request:
                    plain_text = request_json if isinstance(request_json, str) else json.dumps(request_json, ensure_ascii=False)
                    headers["X-Encrypted"] = "true"
                    request_json = {"encrypted": aes_cbc_encrypt_base64(plain_text)}
                response = session.post(url_with_params, headers=headers, json=request_json, timeout=timeout_seconds)

            response_status = response.status_code
            response_text = response.text.strip()
            try:
                json_body = response.json()
            except ValueError:
                json_body = None

            json_body, response_text = maybe_decrypt_response(response, json_body, response_text)

            if response_status not in (429, 500, 502, 503, 504) or attempt >= retry_max:
                break

            wait_seconds = retry_base_seconds * attempt + random.randint(0, 2)
            print(
                f"[WARN] Lingxi check-in temporary failure (http={response_status}), "
                f"retry {attempt}/{retry_max} after {wait_seconds}s"
            )
            time.sleep(wait_seconds)

        except requests.RequestException as exc:
            if attempt >= retry_max:
                print(f"[ERROR] Request failed: {exc}")
                return 3

            wait_seconds = retry_base_seconds * attempt + random.randint(0, 2)
            print(f"[WARN] Request failed: {exc}, retry {attempt}/{retry_max} after {wait_seconds}s")
            time.sleep(wait_seconds)

    message = extract_message(json_body, response_text)
    if response.ok and is_already_checked(json_body, message or response_text):
        print(f"[INFO] Lingxi already checked in today (http={response_status}): {message or 'already checked'}")
        random_sleep(post_min_seconds, post_max_seconds, "lingxi post-action cooldown")
        return 0

    if response.ok and looks_success(json_body, message or response_text):
        print(f"[INFO] Lingxi check-in success (http={response_status}): {message or 'ok'}")
        random_sleep(post_min_seconds, post_max_seconds, "lingxi post-action cooldown")
        return 0

    print(f"[ERROR] Lingxi check-in failed (http={response_status}): {message or response_text}")
    random_sleep(post_min_seconds, post_max_seconds, "lingxi post-action cooldown")
    return 1


if __name__ == "__main__":
    sys.exit(check_in())
