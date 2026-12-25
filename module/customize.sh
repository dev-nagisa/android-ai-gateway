#!/system/bin/sh
# 安装期脚本：只把载荷解到 /data/adb/gw，模块目录里不放大文件
SKIPUNZIP=1
SKIPMOUNT=false

GW=/data/adb/gw

ui_print "- AI Gateway 安装开始"
[ "$BOOTMODE" = true ] || abort "! 请在 Magisk / KernelSU 管理器里刷入，不支持 recovery"
case $ARCH in
  arm64) ;;
  *) abort "! 只支持 arm64 设备" ;;
esac

ui_print "- 建数据目录 $GW"
mkdir -p "$GW/bin" "$GW/glibc" "$GW/scripts" "$GW/ts-state" "$GW/logs"

# 升级时先停旧看门狗和网关，避免旧脚本继续拉起旧进程
ui_print "- 停止旧进程"
for d in /proc/[0-9]*; do
  [ -f "$d/cmdline" ] || continue
  cmd=$(cat "$d/cmdline" 2>/dev/null | tr '\0' ' ')
  case "$cmd" in
    *gw/scripts/boot.sh*) kill -9 "${d#/proc/}" 2>/dev/null ;;
    *bin/new-api*) kill "${d#/proc/}" 2>/dev/null ;;
  esac
done
kill $(pidof tailscaled) 2>/dev/null

ui_print "- 解包模块文件"
unzip -qqo "$ZIPFILE" -x 'META-INF/*' -x 'bin/*' -x 'glibc/*' -x 'scripts/*' -d "$MODPATH"

ui_print "- 解包二进制与 glibc 运行时"
unzip -qqjo "$ZIPFILE" 'bin/*' -d "$GW/bin"
unzip -qqjo "$ZIPFILE" 'glibc/*' -d "$GW/glibc"
unzip -qqjo "$ZIPFILE" 'scripts/*' -d "$GW/scripts"

ui_print "- 设置权限（含 SELinux 上下文，否则 root 下 exec 会被拒）"
set_perm_recursive "$GW/bin" 0 0 0755 0755 "u:object_r:system_file:s0"
set_perm_recursive "$GW/glibc" 0 0 0755 0755 "u:object_r:system_file:s0"
set_perm_recursive "$GW/scripts" 0 0 0755 0755 "u:object_r:system_file:s0"
set_perm "$MODPATH/service.sh" 0 0 0755 "u:object_r:system_file:s0"
set_perm "$MODPATH/uninstall.sh" 0 0 0755 "u:object_r:system_file:s0"

[ -f "$GW/port" ] || echo 3000 > "$GW/port"
[ -f "$GW/allow-src" ] || printf '# 每行一个内网来源 IP/CIDR（与 Tailscale 100.64.0.0/10 冲突时放行回包）\n' > "$GW/allow-src"

ui_print "- 自检：用自带 glibc 运行 new-api --version"
VER=$("$GW/glibc/ld-linux-aarch64.so.1" --library-path "$GW/glibc" \
       "$GW/bin/new-api" --version 2>&1 | head -3)
ui_print "  $VER"

ui_print "================================================="
ui_print " 装完了。重启手机后："
ui_print " 1) 授权 tailscale（二选一）："
ui_print "    有 preauthkey：echo 'tskey-xxx' > /data/adb/gw/authkey"
ui_print "    没 key：su -c 'sh /data/adb/gw/scripts/ops.sh login' 取授权链接"
ui_print " 2) 打开网关：手机浏览器 http://127.0.0.1:3000  （首次进入按提示创建管理员账号）"
ui_print " 详细说明见 /data/adb/modules/ai-gateway/README.md"
ui_print "================================================="
