#!/system/bin/sh
# 开机总入口：拉起 tailscaled 与网关，并每 60s 自愈一次
GW=/data/adb/gw
PORT=$(cat "$GW/port" 2>/dev/null || echo 9983)

harden() {
  # 重建网关端口规则：先放行回环，再拦截其他非 tailnet 来源（旧版本会误拦回环）
  while iptables -D INPUT -p tcp --dport "$PORT" ! -i tailscale0 -j DROP 2>/dev/null; do :; done
  while iptables -D INPUT -p tcp --dport "$PORT" -i lo -j ACCEPT 2>/dev/null; do :; done
  # 清理旧版本默认 3000 端口遗留的规则
  while iptables -D INPUT -p tcp --dport 3000 ! -i tailscale0 -j DROP 2>/dev/null; do :; done
  while iptables -D INPUT -p tcp --dport 3000 -i lo -j ACCEPT 2>/dev/null; do :; done
  iptables -I INPUT -p tcp --dport "$PORT" ! -i tailscale0 -j DROP 2>/dev/null
  iptables -I INPUT 1 -p tcp --dport "$PORT" -i lo -j ACCEPT 2>/dev/null
}

ensure_route() {
  # netd 在开机网络切换时可能清掉 main 表的默认路由，导致 tailscaled 已启动但连不上控制面
  # Magisk 的 busybox sh 会用内置 ip applet，不支持按名字指定 table，必须走 /system/bin/ip
  GWIP=$(/system/bin/ip route show table wlan0 2>/dev/null | awk '/default/{print $3;exit}')
  [ -n "$GWIP" ] || return 0
  if ! /system/bin/ip route show table main 2>/dev/null | grep -q '^default'; then
    /system/bin/ip route add default via "$GWIP" dev wlan0 table main 2>/dev/null \
      && echo "$(date '+%F %T') main default restored via $GWIP" >> "$GW/logs/boot.log"
  fi
}

# 先起网关（不依赖 tailscale），再起 tailscaled，避免开机时浏览器/本地接口久等
sh "$GW/scripts/start-gw.sh"
harden
sh "$GW/scripts/allow-src.sh"
sh "$GW/scripts/start-ts.sh"
sh "$GW/scripts/allow-src.sh"

# 同上：new-api 的进程名是加载器，不是 new-api
gw_pids() { ps -A -o PID,ARGS 2>/dev/null | grep '[b]in/new-api' | awk '{print $1}'; }

# 开机后前 60 秒每 10 秒补一次路由，之后进入 60 秒巡检
n=0
while true; do
  if [ $n -lt 6 ]; then sleep 10; n=$((n+1)); else sleep 60; fi
  ensure_route
  [ -n "$(pidof tailscaled)" ] || sh "$GW/scripts/start-ts.sh"
  [ -n "$(gw_pids)" ] || sh "$GW/scripts/start-gw.sh"
  harden
  sh "$GW/scripts/allow-src.sh"
done
