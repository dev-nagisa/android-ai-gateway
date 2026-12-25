#!/system/bin/sh
# 启动 tailscaled 并修补 Android netd 路由（root 权限）
# v1.0.1: tailscale up 放后台并限时取登录链接，避免无 authkey 时卡死调用方（安装/开机脚本）
GW=/data/adb/gw
SOCK=$GW/tailscaled.sock
LOG=$GW/logs/tailscaled.log

# 开机早期 WiFi 可能还没拿到默认路由：先等网络就绪（最多 30 秒），否则 tailscaled 会卡在无网络状态
i=0
while [ $i -lt 30 ]; do
  # Magisk 的 busybox sh 会用内置 ip applet，不支持按名字指定 table，必须走 /system/bin/ip
  GWIP=$(/system/bin/ip route show table wlan0 2>/dev/null | awk '/default/{print $3;exit}')
  [ -n "$GWIP" ] && break
  sleep 1
  i=$((i+1))
done

mknod /dev/net/tun c 10 200 2>/dev/null
kill $(pidof tailscaled) 2>/dev/null
sleep 1

"$GW/bin/tailscaled" --tun=tailscale0 --statedir="$GW/ts-state" \
    --socket="$SOCK" --port=41641 >>"$LOG" 2>&1 </dev/null &
sleep 2

KEY=""
LS=""
[ -f "$GW/authkey" ] && KEY="--authkey=$(cat "$GW/authkey")"
[ -f "$GW/login-server" ] && LS="--login-server=$(cat "$GW/login-server")"
HOST=$(cat "$GW/hostname" 2>/dev/null || echo android-gw)

# Android 的 main 表没有默认路由，netd 又常重写，WiFi 重连后必须补
[ -n "$GWIP" ] && /system/bin/ip route add default via "$GWIP" dev wlan0 table main 2>/dev/null
/system/bin/ip rule add pref 5210 from all lookup main 2>/dev/null

# up 丢后台：有 authkey / 已登录会自己完成；没 key 只等用户点链接，不阻塞调用方
rm -f "$GW/login-url.txt"
START_LINE=$(wc -l < "$LOG" 2>/dev/null || echo 0)
( "$GW/bin/tailscale" --socket="$SOCK" up $KEY $LS --hostname="$HOST" </dev/null >>"$LOG" 2>&1 ) &

# 最多等 20 秒：已拿到 tailnet IP 就直接走；没登录则从新日志里抠出授权链接存盘
i=0
while [ $i -lt 20 ]; do
  sleep 1
  i=$((i+1))
  # netd 可能刚清掉 main 表默认路由，每次轮询补一次
  M=$(/system/bin/ip route show table wlan0 2>/dev/null | awk '/default/{print $3;exit}')
  [ -n "$M" ] && { /system/bin/ip route show table main 2>/dev/null | grep -q '^default' \
    || /system/bin/ip route add default via "$M" dev wlan0 table main 2>/dev/null; }
  IP=$("$GW/bin/tailscale" --socket="$SOCK" ip -4 2>/dev/null | head -n 1)
  [ -n "$IP" ] && break
  # 只认登录/注册路径的真实授权链接，排除控制面、日志上报、DNS 探测等日志里的 URL
  URL=$(tail -n +$((START_LINE + 1)) "$LOG" 2>/dev/null \
    | grep -vE 'control server key|fetch control key|bootstrapDNS|dial tcp|log\.tailscale\.com' \
    | grep -oE 'https://[^ "]+/[^ "]+' | grep -E '/(a|register)/' | tail -n 1)
  [ -n "$URL" ] && { printf '%s' "$URL" > "$GW/login-url.txt"; break; }
done

# 已上线就清掉过期的授权链接，避免状态里一直显示旧链接
[ -n "$IP" ] && rm -f "$GW/login-url.txt"

# 内网上游与 Tailscale 100.64.0.0/10 冲突时，放行 allow-src 里的来源回包
sh "$GW/scripts/allow-src.sh"

"$GW/bin/tailscale" --socket="$SOCK" status >>"$LOG" 2>&1
