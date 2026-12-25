#!/data/data/com.termux/files/usr/bin/bash
# 在 proot Debian 里启动 New API 网关（Termux 普通用户运行，不用 root）
[ -f "$HOME/gateway.env" ] && . "$HOME/gateway.env"
PORT=${PORT:-9983}

termux-wake-lock 2>/dev/null
exec proot-distro login debian -- bash -lc \
  "mkdir -p /root/logs && exec /root/new-api --port $PORT --log-dir /root/logs"
