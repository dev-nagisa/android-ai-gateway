#!/system/bin/sh
# 卸载时只停进程，数据（数据库/登录状态/授权码）留在 /data/adb/gw
for d in /proc/[0-9]*; do
  [ -f "$d/cmdline" ] || continue
  cmd=$(cat "$d/cmdline" 2>/dev/null | tr '\0' ' ')
  case "$cmd" in
    *gw/scripts/boot.sh*) kill -9 "${d#/proc/}" 2>/dev/null ;;
    *bin/new-api*) kill "${d#/proc/}" 2>/dev/null ;;
  esac
done
kill $(pidof tailscaled) 2>/dev/null
echo "- AI Gateway 已停止；数据保留在 /data/adb/gw"
