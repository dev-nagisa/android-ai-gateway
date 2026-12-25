#!/system/bin/sh
# Magisk 模块开机脚本：等系统就绪后拉起 tailscaled，并做 60s 看门狗
MODDIR=${0%/*}
GW=/data/adb/gw

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 5
sh "$MODDIR/ts-start.sh"

while true; do
  sleep 60
  "$MODDIR/bin/tailscale" --socket="$GW/tailscaled.sock" status >/dev/null 2>&1 \
    || sh "$MODDIR/ts-start.sh"
done
