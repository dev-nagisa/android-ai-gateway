#!/data/data/com.termux/files/usr/bin/bash
# 手机 AI 网关一键安装（在 Termux 里运行，幂等可重复执行）
# 用法：bash install.sh [--authkey=xxx] [--login-server=https://...] [--port=3000]
set -u

KIT=$(cd "$(dirname "$0")" && pwd)
GW=/data/adb/gw
MOD=/data/adb/modules/tailscaled-daemon
SOCK=$GW/tailscaled.sock
PORT=3000
AUTHKEY=""
LOGIN_SERVER=""

for a in "$@"; do
  case $a in
    --authkey=*)      AUTHKEY=${a#*=} ;;
    --login-server=*) LOGIN_SERVER=${a#*=} ;;
    --port=*)         PORT=${a#*=} ;;
  esac
done

say() { printf '\n== %s\n' "$*"; }
die() { printf '\n!! %s\n' "$*"; exit 1; }

say "0/7 环境检查"
[ "$(uname -m)" = "aarch64" ] || die "需要 arm64 设备"
[ -d "$KIT/bin" ] || die "找不到 bin/，请在懒人包目录里运行"
command -v su >/dev/null 2>&1 || die "没有 su，先确认 Magisk 已 root"
su -c id 2>/dev/null | grep -q 'uid=0' || die "su 拿不到 root 权限"
df -h /data 2>/dev/null | awk 'NR==2 {print "   /data 可用: "$4}'

say "1/7 安装依赖"
pkg install -y proot-distro curl >/dev/null 2>&1 || die "pkg 安装失败，检查网络或换镜像"
command -v python3 >/dev/null 2>&1 || pkg install -y python >/dev/null 2>&1 || \
  echo "   提示：python 未装上，批量导入模型时需手动安装"

say "2/7 部署 Magisk 模块（tailscaled）"
su -c "mkdir -p $GW/ts-state $MOD/bin"
su -c "cp -f $KIT/bin/tailscaled $KIT/bin/tailscale $MOD/bin/"
su -c "cp -f $KIT/root/module.prop $KIT/root/service.sh $KIT/root/ts-start.sh $MOD/"
su -c "chmod 755 $MOD/bin/tailscaled $MOD/bin/tailscale $MOD/service.sh $MOD/ts-start.sh"
su -c "chmod 644 $MOD/module.prop"

say "3/7 写入登录凭据"
if [ -n "$AUTHKEY" ]; then
  su -c "printf '%s' '$AUTHKEY' > $GW/authkey && chmod 600 $GW/authkey"
  echo "   已写入 authkey"
else
  echo "   未提供 authkey —— tailscaled 起来后会打印登录链接，用别的设备打开授权"
fi
if [ -n "$LOGIN_SERVER" ]; then
  su -c "printf '%s' '$LOGIN_SERVER' > $GW/login-server"
  echo "   已写入 login-server"
fi

say "4/7 启动 tailscaled"
su -c "sh $MOD/ts-start.sh"
sleep 3
TSIP=$(su -c "$MOD/bin/tailscale --socket=$SOCK ip -4 2>/dev/null" | head -1)
echo "   tailscale IP: ${TSIP:-未上线（去 tailscaled.log 看登录链接或报错）}"

say "5/7 安装 Debian (proot)"
ROOTFS=$PREFIX/var/lib/proot-distro/installed-rootfs/debian
if [ -d "$ROOTFS" ]; then
  echo "   已安装，跳过"
else
  proot-distro install debian || die "Debian 安装失败（可 termux-change-repo 换镜像后重试）"
fi

say "6/7 部署网关二进制"
cp -f "$KIT/bin/new-api" "$ROOTFS/root/new-api" || die "复制 new-api 失败"
chmod 755 "$ROOTFS/root/new-api"
echo "   位置: $ROOTFS/root/new-api（数据会落在 $ROOTFS/root/one-api.db）"

say "7/7 配置自启并启动网关"
mkdir -p "$HOME/.termux/boot"
cp -f "$KIT/termux/newapi-start.sh" "$HOME/newapi-start.sh"
cp -f "$KIT/termux/ops.sh" "$HOME/ops.sh"
cp -f "$KIT/termux/import-channels.py" "$HOME/import-channels.py"
cp -f "$KIT/termux/boot/gateway.sh" "$HOME/.termux/boot/gateway.sh"
[ -f "$HOME/channels.json" ] || cp -f "$KIT/templates/channels.example.json" "$HOME/channels.json"
chmod 755 "$HOME/newapi-start.sh" "$HOME/ops.sh" "$HOME/.termux/boot/gateway.sh"
printf 'PORT=%s\n' "$PORT" > "$HOME/gateway.env"

PID=$(pidof new-api 2>/dev/null) && kill $PID 2>/dev/null
nohup bash "$HOME/newapi-start.sh" >>"$HOME/newapi.out" 2>&1 &
termux-wake-lock 2>/dev/null
sleep 10

if curl -sf -m 5 "http://127.0.0.1:$PORT/api/status" >/dev/null 2>&1; then
  echo "   网关已响应"
else
  echo "   网关暂未响应（proot 首次启动较慢，稍后跑 sh ~/ops.sh status）"
fi

cat <<SUMMARY

================ 安装完成 ================
Web UI      : http://127.0.0.1:3000   (首次进入按提示创建管理员账号)
客户端 base_url: http://${TSIP:-<手机tailnetIP>}:${PORT}/v1
数据文件    : $ROOTFS/root/one-api.db*  ← 连同 -wal/-shm 一起备份

下一步：
  sh ~/ops.sh status                  # 三项体检
  sh ~/ops.sh fw                      # 只放行 tailnet（需 root）
  python ~/import-channels.py ~/channels.json --token=<系统访问令牌>

重启手机后再跑一次 ops.sh status，仍三项 OK 即完成。
=========================================
SUMMARY
