#!/bin/bash
# 在 Mac 上把懒人包推到手机（需 USB 调试已开启并已授权）
set -euo pipefail
KIT=$(cd "$(dirname "$0")/.." && pwd)

adb devices | awk 'NR>1 && $2=="device"{found=1} END{exit !found}' || {
  echo "没检测到已授权设备：连 USB、开「USB 调试」，手机上点允许"
  exit 1
}

echo "推送 $KIT ..."
adb push "$KIT" /sdcard/Download/

cat <<'NEXT'

已推送。手机上打开 Termux，依次执行：

  termux-setup-storage
  cp -r ~/storage/downloads/android-gateway-kit ~/
  cd ~/android-gateway-kit
  bash install.sh --authkey=<你的 preauthkey>

NEXT
