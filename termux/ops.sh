#!/data/data/com.termux/files/usr/bin/bash
# 手机 AI 网关运维脚本（Termux 侧）
# 用法：sh ~/ops.sh {status|ip|logs|restart|ts|fw}
[ -f "$HOME/gateway.env" ] && . "$HOME/gateway.env"
PORT=${PORT:-3000}
SOCK=/data/adb/gw/tailscaled.sock
MOD=/data/adb/modules/tailscaled-daemon

gw_up() { curl -sf -m 3 "http://127.0.0.1:$PORT/api/status" >/dev/null 2>&1; }
tsrun() { su -c "$MOD/bin/tailscale --socket=$SOCK $*" 2>/dev/null; }

case "$1" in
  status)
    if gw_up; then echo "gateway  : OK   http://127.0.0.1:$PORT"; else echo "gateway  : DOWN"; fi
    if [ -n "$(pidof new-api)" ]; then
      echo "process  : OK   pid=$(pidof new-api)"
    else
      echo "process  : DOWN"
    fi
    if tsrun status >/dev/null 2>&1; then
      echo "tailscale: OK   $(tsrun ip -4)"
    else
      echo "tailscale: DOWN"
    fi
    ;;
  ip)
    tsrun ip -4
    ;;
  logs)
    echo "--- gateway (termux) ---"
    tail -n 20 "$HOME/newapi.out" 2>/dev/null
    echo "--- gateway (app) ---"
    proot-distro login debian -- bash -lc 'tail -n 20 /root/logs/*.log 2>/dev/null' 2>/dev/null
    echo "--- tailscaled ---"
    su -c 'tail -n 20 /data/adb/gw/tailscaled.log' 2>/dev/null
    ;;
  restart)
    kill $(pidof new-api) 2>/dev/null
    sleep 2
    nohup bash "$HOME/newapi-start.sh" >>"$HOME/newapi.out" 2>&1 &
    sleep 8
    if gw_up; then echo "gateway  : restarted OK"; else echo "gateway  : FAILED, 见 sh ~/ops.sh logs"; fi
    ;;
  ts)
    su -c "sh $MOD/ts-start.sh"
    sleep 3
    tsrun status | head -3
    ;;
  fw)
    su -c "iptables -C INPUT -p tcp --dport $PORT ! -i tailscale0 -j DROP 2>/dev/null \
      || iptables -I INPUT -p tcp --dport $PORT ! -i tailscale0 -j DROP
      iptables -S INPUT | grep -- '--dport $PORT'"
    ;;
  *)
    echo "usage: ops.sh {status|ip|logs|restart|ts|fw}"
    ;;
esac
