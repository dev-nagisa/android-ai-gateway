#!/system/bin/sh
# 放行 /data/adb/gw/allow-src 里列出的内网来源（每行一个 IP/CIDR，支持 # 注释）
# 这些来源可能也落在 100.64.0.0/10，会被 Tailscale 的 ts-input 末尾 DROP 掉
GW=/data/adb/gw
[ -f "$GW/allow-src" ] || exit 0

grep -v '^[[:space:]]*#' "$GW/allow-src" | while read -r SRC; do
  [ -n "$SRC" ] || continue
  # 写进 ts-input 链最前面，先于同链末尾的 100.64.0.0/10 DROP
  if iptables -S ts-input >/dev/null 2>&1; then
    iptables -C ts-input -s "$SRC" -j ACCEPT 2>/dev/null \
      || iptables -I ts-input 1 -s "$SRC" -j ACCEPT 2>/dev/null
  fi
  # 顶层 INPUT 也保留一条，tailscaled 还没建链时立即可用
  iptables -C INPUT -s "$SRC" -j ACCEPT 2>/dev/null \
    || iptables -I INPUT 1 -s "$SRC" -j ACCEPT 2>/dev/null
done
exit 0
