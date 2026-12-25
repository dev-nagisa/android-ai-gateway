#!/system/bin/sh
# 运维命令（root）：su -c 'sh /data/adb/gw/scripts/ops.sh <cmd>'
GW=/data/adb/gw
SOCK=$GW/tailscaled.sock
PORT=$(cat "$GW/port" 2>/dev/null || echo 9983)

ts() { "$GW/bin/tailscale" --socket="$SOCK" "$@" 2>/dev/null; }

# new-api 由 glibc 加载器拉起，进程名不是 new-api，pidof 找不到；按命令行匹配
gw_pids() { ps -A -o PID,ARGS 2>/dev/null | grep '[b]in/new-api' | awk '{print $1}'; }

# 有 curl 时用 HTTP 状态接口确认网关真的可用（无 curl 的老设备只看进程）
gw_up() {
  command -v curl >/dev/null 2>&1 || return 0
  curl -sf -m 3 "http://127.0.0.1:$PORT/api/status" >/dev/null 2>&1
}

case "$1" in
  status)
    if [ -z "$(gw_pids)" ]; then
      echo "gateway  : DOWN"
    elif gw_up; then
      echo "gateway  : OK  pid=$(gw_pids | tr '\n' ' ')"
    else
      echo "gateway  : HTTP FAIL  pid=$(gw_pids | tr '\n' ' ')（看 logs；若本机访问超时检查 iptables 是否放行 lo）"
    fi
    if [ -n "$(pidof tailscaled)" ]; then
      echo "tailscale: OK  $(ts ip -4 | head -1)"
    else
      echo "tailscale: DOWN"
    fi
    echo "port     : $PORT"
    [ -f "$GW/login-url.txt" ] && echo "登录链接 : $(cat "$GW/login-url.txt")"
    ;;
  ip)
    ts ip -4
    ;;
  login)
    [ -f "$GW/login-url.txt" ] && { echo "在浏览器打开授权："; cat "$GW/login-url.txt"; echo; }
    [ -f "$GW/login-url.txt" ] || { U=$(grep -oE 'https://[^ "]+' "$GW/logs/tailscaled.log" 2>/dev/null | tail -n 1); [ -n "$U" ] && { echo "在浏览器打开授权："; echo "$U"; }; }
    ts login 2>/dev/null || ts up
    ;;
  diag)
    echo "--- glibc 加载器自检 ---"
    "$GW/glibc/ld-linux-aarch64.so.1" --library-path "$GW/glibc" "$GW/bin/new-api" --version 2>&1 | head -3
    echo "--- 文件 ---"
    ls -l "$GW/bin"
    ;;
  logs)
    echo "--- tailscaled ---"
    tail -n 15 "$GW/logs/tailscaled.log" 2>/dev/null
    echo "--- new-api ---"
    tail -n 25 "$GW/logs/new-api.log" 2>/dev/null
    ;;
  restart)
    kill $(gw_pids) 2>/dev/null
    sleep 2
    sh "$GW/scripts/start-gw.sh"
    # 最多等 10 秒让 HTTP 接口就绪
    i=0
    while [ $i -lt 10 ]; do
      sleep 1
      i=$((i+1))
      [ -n "$(gw_pids)" ] && gw_up && { echo "gateway: restarted"; exit 0; }
    done
    echo "gateway: FAILED"
    tail -n 5 "$GW/logs/new-api.log" 2>/dev/null
    ;;
  restart-ts)
    sh "$GW/scripts/start-ts.sh"
    sleep 3
    sh "$GW/scripts/allow-src.sh"
    ts status | head -3
    ;;
  *)
    echo "usage: ops.sh {status|ip|login|diag|logs|restart|restart-ts}"
    ;;
esac
