#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
jdb_official_v1.9.44.21.apk 接口 V2 签名复现脚本
================================================

分析结论（REA + blutter Dart 3.14 反编译 libapp.so + libsecurity.so 反汇编）：

1. 原生层（lib/arm64-v8a/libsecurity.so）
   - `SecurityUtil.apiKeyIdV2()` -> 常量 "zgderkluz0"（V2 的 app key id）
   - `SecurityUtil.apiSignV2(String)` -> 对入参做两级加盐 SHA-256：
         h1 = sha256(T1 || msg)
         out = hex(sha256(T2 || h1))
     其中 T1/T2 是 .rodata 里两段 64 字节常量表（下方已内嵌）。
     该算法用于「设备注册」请求的 X-JD-Sign（HMAC key 未知时的 bootstrap 签名）。

2. Dart 层（package:astarte/net/api_signer.dart, ApiSigner）
   - 设备注册：POST /api/v2/devices，JSON body 为
         {"platform":"android","app_version":"official","app_version_number":"1.9.44"}
     请求头：X-JD-Key / X-JD-Ts / X-JD-Nonce / X-JD-Sign
     canonical = "\n".join(["JD2", "POST", "/api/v2/devices", "",
                             sha256(body).hexdigest(), ts, nonce, keyId])
     X-JD-Sign = apiSignV2(canonical)
     成功返回 {"device_id": "zgderkluz0.xxx", "device_secret": "..."}

   - 普通接口（如 GET /api/v1/startup）：
     canonical = "\n".join(["JD2", method, path, query, bodyHash, ts, nonce, device_id])
       * path    : RequestOptions.uri.path（完整路径，如 "/api/v1/startup"）
       * query   : Uri.query（不含 '?'，与 URL 中一致；无则 ""）
       * bodyHash: body 为字节数组时 = sha256(body).hexdigest()；
                   body 为 null（GET 等）时 = sha256(空).hexdigest()
                   (= e3b0c442...b855)；body 为 FormData 时 = "UNSIGNED"
       * ts      : Unix 秒级时间戳（_now = 秒 + 时钟偏移）
       * nonce   : 24 位 [A-Za-z0-9] 随机串
       * device_id: 注册返回的 device_id
     X-JD-Sign = hex(HMAC-SHA256(key=device_secret, msg=canonical))
     请求头：X-JD-Device / X-JD-Ts / X-JD-Nonce / X-JD-Sign

   - 老版本 jdsignature 头在 ApiSigner::signRequest 里也会一起带上（legacy 兼容）：
         jdsignature = "{ts_sec}.{salt2}.{md5(ts_sec + salt1)}"

用法：
    python3 jdb_sign_v2.py                 # 注册设备并调用 /api/v1/startup
    python3 jdb_sign_v2.py --no-register   # 复用上次保存的设备 (device.json)
"""
from __future__ import annotations

import argparse
import hashlib
import hmac
import json
import os
import random
import string
import sys
import time

import requests

# ---------------------------------------------------------------------------
# 常量
# ---------------------------------------------------------------------------

# libsecurity.so .rodata 中 apiSignV2 的两段 64 字节加盐表
SALT_T1 = bytes.fromhex(
    "5307070e02520e03530e530e0453020000"
    "5355550052000f05040200045353575306535000"
    "0e0300500703040e0e040404040502520706015407500e07045400"
)

SALT_T2 = bytes.fromhex(
    "396d6d6468386469396439646e39686a6a393f3f6a386a656f6e686a6e39393d"
    "396c393a6a64696a3a6d696e64646e6e6e6e6f68386d6c6b3e6d3a646d6e3e6a"
)

# apiKeyIdV2() 固定返回值
API_KEY_ID = "zgderkluz0"

BASE_URL = "https://jdforrepam.com"
USER_AGENT = "Dart/3.14 (dart:io)"
APP_VERSION_NUMBER = "1.9.44"

NONCE_ALPHABET = string.ascii_uppercase + string.ascii_lowercase + string.digits


# ---------------------------------------------------------------------------
# V2 签名
# ---------------------------------------------------------------------------

def api_sign_v2(message: str) -> str:
    """复现 SecurityUtil.apiSignV2(message)：两级加盐 SHA-256。"""
    h1 = hashlib.sha256(SALT_T1 + message.encode("utf-8")).digest()
    return hashlib.sha256(SALT_T2 + h1).hexdigest()


def make_nonce(length: int = 24) -> str:
    """复现 ApiSigner._nonce()：SecureRandom 取 24 位字母数字。"""
    return "".join(random.choice(NONCE_ALPHABET) for _ in range(length))


def _api_path(path: str) -> str:
    """复现 ApiSigner._apiPath()：
    在 uri.path 中查找 '/api/'，仅当其前面存在前缀（index > 0）时截掉前缀；
    '/api/...' 位于开头时原样返回完整路径（如 '/api/v1/startup'）。
    """
    idx = path.find("/api/")
    if idx > 0:
        return path[:idx]
    return path


def _body_hash(body: bytes | None) -> str:
    """复现 ApiSigner._bodyHash()：
    body 为字节数组时返回 sha256(body) hex；无 body（null/空）时返回 sha256(空) 的 hex。
    """
    if not body:
        return hashlib.sha256(b"").hexdigest()
    return hashlib.sha256(body).hexdigest()


def build_canonical(method: str, path: str, query: str, body_hash: str,
                    ts: int, nonce: str, device_id: str) -> str:
    """复现 ApiSigner._canonical()：8 段以 '\\n' 连接。"""
    return "\n".join([
        "JD2",
        method.upper(),
        _api_path(path),
        query,
        body_hash,
        str(ts),
        nonce,
        device_id,
    ])


def sign_request(device_id: str, device_secret: str, method: str, path: str,
                 query: str = "", body: bytes | None = None, ts: int | None = None,
                 nonce: str | None = None) -> dict:
    """按 ApiSigner.signRequest 生成 X-JD-* 请求头。"""
    ts = int(time.time()) if ts is None else ts
    nonce = make_nonce() if nonce is None else nonce
    canonical = build_canonical(
        method, path, query, _body_hash(body), ts, nonce, device_id
    )
    signature = hmac.new(
        device_secret.encode("utf-8"), canonical.encode("utf-8"), hashlib.sha256
    ).hexdigest()
    return {
        "X-JD-Device": device_id,
        "X-JD-Ts": str(ts),
        "X-JD-Nonce": nonce,
        "X-JD-Sign": signature,
    }


# ---------------------------------------------------------------------------
# 设备注册（bootstrap）
# ---------------------------------------------------------------------------

def register_device(session: requests.Session | None = None) -> dict:
    """POST /api/v2/devices，用 apiSignV2 + X-JD-Key 换 device_id/device_secret。"""
    session = session or requests.Session()
    ts = int(time.time())
    nonce = make_nonce()
    body = json.dumps(
        {
            "platform": "android",
            "app_version": "official",
            "app_version_number": APP_VERSION_NUMBER,
        },
        separators=(",", ":"),
    ).encode("utf-8")

    canonical = "\n".join([
        "JD2",
        "POST",
        "/api/v2/devices",
        "",
        hashlib.sha256(body).hexdigest(),
        str(ts),
        nonce,
        API_KEY_ID,
    ])
    signature = api_sign_v2(canonical)

    headers = {
        "Accept": "application/json",
        "accept-language": "en-US",
        "User-Agent": USER_AGENT,
        "Content-Type": "application/json",
        "X-JD-Key": API_KEY_ID,
        "X-JD-Ts": str(ts),
        "X-JD-Nonce": nonce,
        "X-JD-Sign": signature,
    }
    resp = session.post(BASE_URL + "/api/v2/devices", data=body, headers=headers, timeout=20)
    data = resp.json()
    if data.get("success") != 1:
        raise RuntimeError(f"register failed: {data}")
    return data["data"]


# ---------------------------------------------------------------------------
# 业务接口调用示例
# ---------------------------------------------------------------------------

def get_startup(session: requests.Session, device_id: str, device_secret: str,
                app_channel: str = "official", last_ad_id: str = "") -> requests.Response:
    """调用 GET /api/v1/startup（V2 签名）。"""
    path = "/api/v1/startup"
    query = (
        f"last_ad_id={last_ad_id}"
        f"&platform=android"
        f"&app_channel={app_channel}"
        f"&app_version=official"
        f"&app_version_number={APP_VERSION_NUMBER}"
    )
    headers = {
        "Accept": "application/json",
        "accept-language": "en-US",
        "User-Agent": USER_AGENT,
        **sign_request(device_id, device_secret, "GET", path, query=query),
    }
    return session.get(BASE_URL + path + "?" + query, headers=headers, timeout=20)


def _load_device(path: str):
    if not os.path.exists(path):
        return None
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def _save_device(path: str, data: dict):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)


def main(argv=None):
    parser = argparse.ArgumentParser(description="JavDB app V2 API request signer")
    parser.add_argument("--no-register", action="store_true",
                        help="复用 device.json 里已保存的设备，不重新注册")
    parser.add_argument("--device-file", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "device.json"))
    args = parser.parse_args(argv)

    session = requests.Session()

    device = None
    if args.no_register:
        device = _load_device(args.device_file)
        if not device:
            print("[-] 没有已保存的设备，改为重新注册", file=sys.stderr)
    if not device:
        device = register_device(session)
        _save_device(args.device_file, device)
    print("[+] device_id     =", device["device_id"])
    print("[+] device_secret =", device["device_secret"][:16] + "...")

    resp = get_startup(session, device["device_id"], device["device_secret"])
    print("[+] HTTP", resp.status_code)
    payload = resp.json()
    print("[+] success =", payload.get("success"), "action =", payload.get("action"))
    settings = ((payload.get("data") or {}).get("settings") or {})
    print("[+] settings.VERSION =", settings.get("VERSION"))
    print(json.dumps(payload, ensure_ascii=False)[:400])
    return 0 if payload.get("success") == 1 else 1


if __name__ == "__main__":
    raise SystemExit(main())
