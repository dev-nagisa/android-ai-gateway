#!/system/bin/sh
# 卸载时只停进程，数据（数据库/登录状态/授权码）留在 /data/adb/gw
kill $(ps -A -o PID,ARGS 2>/dev/null | grep '[b]in/new-api' | awk '{print $1}') 2>/dev/null
kill $(pidof tailscaled) 2>/dev/null
echo "- AI Gateway 已停止；数据保留在 /data/adb/gw"
