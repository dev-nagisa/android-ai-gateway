#!/system/bin/sh
# 启动 tailscaled 并修补 Android netd 路由（root 权限，唯一入口）
# 被模块 service.sh 与 ops.sh ts 共用
MODDIR=${0%/*}
GW=/data/adb/gw
SOCK=$GW/tailscaled.sock

mknod /dev/net/tun c 10 200 2>/dev/null
kill $(pidof tailscaled) 2>/dev/null
sleep 1

"$MODDIR/bin/tailscaled" --tun=tailscale0 --statedir="$GW/ts-state" \
    --socket="$SOCK" --port=41641 >>"$GW/tailscaled.log" 2>&1 &
sleep 2

KEY=""
LS=""
[ -f "$GW/authkey" ] && KEY="--authkey=$(cat "$GW/authkey")"
[ -f "$GW/login-server" ] && LS="--login-server=$(cat "$GW/login-server")"

"$MODDIR/bin/tailscale" --socket="$SOCK" up $KEY $LS \
    --hostname="${TS_HOSTNAME:-android-gw}" >>"$GW/tailscaled.log" 2>&1

# Android 的 main 表没有默认路由，netd 又常重写，WiFi 重连后必须补
GWIP=$(ip route show table wlan0 2>/dev/null | awk '/default/{print $3;exit}')
[ -n "$GWIP" ] && ip route add default via "$GWIP" dev wlan0 table main 2>/dev/null
ip rule add pref 5210 from all lookup main 2>/dev/null

"$MODDIR/bin/tailscale" --socket="$SOCK" status >>"$GW/tailscaled.log" 2>&1
