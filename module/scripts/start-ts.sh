#!/system/bin/sh
# 启动 tailscaled 并修补 Android netd 路由（root 权限）
# v1.0.1: tailscale up 放后台并限时取登录链接，避免无 authkey 时卡死调用方（安装/开机脚本）
GW=/data/adb/gw
SOCK=$GW/tailscaled.sock
LOG=$GW/logs/tailscaled.log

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
GWIP=$(ip route show table wlan0 2>/dev/null | awk '/default/{print $3;exit}')
[ -n "$GWIP" ] && ip route add default via "$GWIP" dev wlan0 table main 2>/dev/null
ip rule add pref 5210 from all lookup main 2>/dev/null

# up 丢后台：有 authkey / 已登录会自己完成；没 key 只等用户点链接，不阻塞调用方
rm -f "$GW/login-url.txt"
START_LINE=$(wc -l < "$LOG" 2>/dev/null || echo 0)
( "$GW/bin/tailscale" --socket="$SOCK" up $KEY $LS --hostname="$HOST" </dev/null >>"$LOG" 2>&1 ) &

# 最多等 12 秒：已拿到 tailnet IP 就直接走；没登录则从新日志里抠出授权链接存盘
i=0
while [ $i -lt 12 ]; do
  sleep 1
  i=$((i+1))
  IP=$("$GW/bin/tailscale" --socket="$SOCK" ip -4 2>/dev/null | head -n 1)
  [ -n "$IP" ] && break
  URL=$(tail -n +$((START_LINE + 1)) "$LOG" 2>/dev/null | grep -oE 'https://[^ "]+' | tail -n 1)
  [ -n "$URL" ] && { printf '%s' "$URL" > "$GW/login-url.txt"; break; }
done

"$GW/bin/tailscale" --socket="$SOCK" status >>"$LOG" 2>&1
