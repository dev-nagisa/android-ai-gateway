#!/bin/sh
# 合成可刷入的 Magisk 模块包 -> dist/ai-gateway-module.zip
set -e
cd "$(dirname "$0")"
for f in bin/tailscale bin/tailscaled bin/new-api glibc/ld-linux-aarch64.so.1 META-INF/com/google/android/update-binary LICENSE; do
  [ -f "$f" ] || { echo "缺少 $f（见 README「从源码打包」）" >&2; exit 1; }
done
S=$(mktemp -d)
trap 'rm -rf "$S"' EXIT
cp module/customize.sh module/module.prop module/README.md module/service.sh module/uninstall.sh "$S/"
cp LICENSE "$S/"
mkdir -p "$S/scripts" "$S/bin" "$S/glibc" "$S/META-INF"
cp module/scripts/*.sh "$S/scripts/"
cp bin/* "$S/bin/"
cp glibc/* "$S/glibc/"
cp -R META-INF/. "$S/META-INF/"
chmod 755 "$S/customize.sh" "$S/service.sh" "$S/uninstall.sh" "$S/scripts/"*.sh "$S/META-INF/com/google/android/update-binary"
mkdir -p dist
rm -f dist/ai-gateway-module.zip
(cd "$S" && zip -qr -X "$OLDPWD/dist/ai-gateway-module.zip" .)
echo "built dist/ai-gateway-module.zip"
