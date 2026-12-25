#!/data/data/com.termux/files/usr/bin/bash
# Termux:Boot 开机自启（install.sh 会把它放到 ~/.termux/boot/）
nohup bash "$HOME/newapi-start.sh" >>"$HOME/newapi.out" 2>&1 &
