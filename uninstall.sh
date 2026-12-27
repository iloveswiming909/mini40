#!/bin/bash
# Removes mini40 and returns to the stock 60 Hz screen. Use: bash uninstall.sh   then restart.
[ "$(id -u)" != 0 ] || { echo "Please run this without sudo: bash uninstall.sh"; exit 1; }
C="$HOME/.config"; E="$C/gamescope-session-plus/sessions.d/steam"; L="$C/gamescope/scripts/odin2mini.lcd.lua"
sudo bash -c 'systemctl disable --quiet odin2mini-80hz.service; rm -f /etc/systemd/system/odin2mini-80hz.service; systemctl daemon-reload
rm -rf /etc/odin2mini-80hz /var/lib/odin2mini-80hz "$1/homebrew/plugins/mini40" "$1/homebrew/plugins/odin2mini-40fps"' _ "$HOME" || { echo "Not removed."; exit 1; }
grep -qs ODIN2MINI_80HZ "$L" && rm -f "$L"
if [ -f "$E" ]; then
    if grep -q '^# AYN Odin 2 Mini 40 fps mode' "$E"; then rm "$E"; else sed -i '/^# >>> mini40/,/^# <<< mini40/d' "$E"; fi
    [ -s "$E" ] || rm -f "$E"
fi
echo "Removed. Please restart."
if ls -d "$HOME"/.local/share/mini40/backup-* >/dev/null 2>&1; then echo "Copies of files that were replaced are in ~/.local/share/mini40/"; fi
