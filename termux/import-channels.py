#!/usr/bin/env python3
"""批量导入内网模型到 New API：先验连通性，再建渠道。

用法: python ~/import-channels.py ~/channels.json --token=<系统访问令牌>
失败项会写到 ~/channels-pending.json，可照着在网页里手填。
"""
import json
import os
import sys
import urllib.error
import urllib.request

GW = os.environ.get("GW", "http://127.0.0.1:9983")


def call(url, payload=None, headers=None, timeout=10):
    """发一个请求，返回 (状态码, 响应文本)。"""
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(url, data=data, headers=headers or {})
    if data:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except Exception as e:  # 网络层错误统一按失败处理
        return 0, str(e)


def check_upstream(ch):
    """确认内网服务可达，并尽量列出现有模型。"""
    url = ch["base_url"].rstrip("/") + "/v1/models"
    code, body = call(url, headers={"Authorization": "Bearer " + ch.get("key", "")}, timeout=5)
    if code != 200:
        return False, f"HTTP {code}"
    try:
        names = [m.get("id") for m in json.loads(body).get("data", [])]
    except ValueError:
        return True, "响应非 JSON"
    return True, f"{len(names)} 个模型: " + ",".join(names[:6])


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    path = sys.argv[1]
    token = next((a.split("=", 1)[1] for a in sys.argv[2:] if a.startswith("--token=")), "")
    channels = json.load(open(path))

    print(f"目标网关: {GW}   渠道数: {len(channels)}\n")
    pending = []
    for ch in channels:
        name = ch.get("name", ch.get("base_url", "?"))
        ok, info = check_upstream(ch)
        print(f"[探测] {name:20s} {ch['base_url']:32s} {'OK ' if ok else 'FAIL'} {info}")
        if not ok:
            pending.append(ch)
            continue
        body = {
            "name": name,
            "type": ch.get("type", 1),
            "base_url": ch["base_url"],
            "key": ch.get("key", "sk-local"),
            "models": ch.get("models", ""),
            "group": ch.get("group", "default"),
            "status": 1,
        }
        headers = {"Authorization": "Bearer " + token, "New-Api-User": "1"}
        code, resp = call(GW + "/api/channel", body, headers)
        good = code == 200 and '"success":true' in resp.replace(" ", "")
        print(f"[导入] {name:20s} {'成功' if good else f'失败 HTTP {code}'} {resp[:120]}")
        if not good:
            pending.append(ch)

    out = os.path.expanduser("~/channels-pending.json")
    if pending:
        json.dump(pending, open(out, "w"), ensure_ascii=False, indent=2)
        print(f"\n{len(pending)} 个未成功，已写入 {out}")
        print("若报 401/403：到 New API「设置」里生成系统访问令牌，或照该文件在网页手填。")
    else:
        print("\n全部渠道导入完成。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
