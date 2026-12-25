#!/system/bin/sh
# Magisk 模块开机脚本（root）：等系统就绪后交给 boot.sh，内含 60s 看门狗
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 8
sh /data/adb/gw/scripts/boot.sh
