#!/system/bin/sh
# 用自带的 glibc 加载器跑 New API（它是动态链接 glibc 的，bionic 加载不了）
GW=/data/adb/gw
PORT=$(cat "$GW/port" 2>/dev/null || echo 3000)

# new-api 由 glibc 加载器拉起，进程名不是 new-api，pidof 找不到；按命令行匹配
gw_pids() { ps -A -o PID,ARGS 2>/dev/null | grep '[b]in/new-api' | awk '{print $1}'; }
[ -n "$(gw_pids)" ] && exit 0

# 数据目录固定为 /data/adb/gw（SQLite 默认文件名 one-api.db）
cd "$GW" || exit 1
"$GW/glibc/ld-linux-aarch64.so.1" --library-path "$GW/glibc" \
    "$GW/bin/new-api" --port "$PORT" --log-dir "$GW/logs" >>"$GW/logs/new-api.log" 2>&1 &
