#!/system/bin/sh
# 开机总入口：拉起 tailscaled 与网关，并每 60s 自愈一次
GW=/data/adb/gw
PORT=$(cat "$GW/port" 2>/dev/null || echo 3000)

harden() {
  # 只允许 tailnet 访问网关端口，内网其他机器扫不到
  iptables -C INPUT -p tcp --dport "$PORT" ! -i tailscale0 -j DROP 2>/dev/null \
    || iptables -I INPUT -p tcp --dport "$PORT" ! -i tailscale0 -j DROP 2>/dev/null
}

sh "$GW/scripts/start-ts.sh"
sh "$GW/scripts/start-gw.sh"
harden

# 同上：new-api 的进程名是加载器，不是 new-api
gw_pids() { ps -A -o PID,ARGS 2>/dev/null | grep '[b]in/new-api' | awk '{print $1}'; }

while true; do
  sleep 60
  [ -n "$(pidof tailscaled)" ] || sh "$GW/scripts/start-ts.sh"
  [ -n "$(gw_pids)" ] || sh "$GW/scripts/start-gw.sh"
  harden
done
