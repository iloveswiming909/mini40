#!/bin/bash
# Installs mini40 on an AYN Odin 2 Mini running Armada. Use: bash install.sh   (it asks for your password when needed)
# Everything it does is also written to ~/mini40-install.log. Undo with: bash uninstall.sh
[ "$(id -u)" != 0 ] || { echo "Please run this without sudo: bash install.sh"; exit 1; }
P="$(cd "$(dirname "$0")" && pwd)"; C="$HOME/.config"; LOCAL="$HOME/.local/share/mini40"; LOG="$HOME/mini40-install.log"
exec > >(tee "$LOG") 2>&1
stop() { echo; echo "NOT INSTALLED: $1"; echo "Log: $LOG"; sleep 0.2; exit 1; }
. /etc/os-release; NOW="$(uname -r) $(uname -v)"
MODEL=$(tr -d '\0' 2>/dev/null </sys/firmware/devicetree/base/model); BAT=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null || echo 0)
echo "mini40 installer, $(date)"
echo "version: $(git -C "$P" rev-parse --short HEAD 2>/dev/null || echo unknown)"
echo "model:   ${MODEL:-unknown}"; echo "system:  $ID $VERSION"; echo "kernel:  $NOW"; echo "battery: $BAT%"
echo "Decky:   $([ -d "$HOME/homebrew/plugins" ] && echo found || echo "not found")"; echo

[ "$MODEL" = "AYN Odin 2 Mini" ] || stop "this only works on the AYN Odin 2 Mini."
[ "$ID" = armada ] || stop "this only works on Armada."
# These files are read after ours, so they would win and could offer untested refresh rates.
X=$(grep -lE '^[^#]*(CUSTOM_REFRESH_RATES|STEAM_DISPLAY_REFRESH_LIMITS|DRM_MODE)=' /etc/environment.d/*.conf "$C"/environment.d/*.conf 2>/dev/null)
[ -z "$X" ] || stop "another refresh rate setting is in the way. Move or delete this, then try again: $X"
X=$(grep -l 'ayn-odin-2-mini' "$C"/gamescope/scripts/*.lua 2>/dev/null | grep -v '/odin2mini.lcd.lua$')
[ -z "$X" ] || stop "another screen profile for this device is in the way. Move or delete this, then try again: $X"

# A module counts only if it was built for this kernel, from the source in this folder.
SRC=$(sha256sum <"$P/kernel/odin2mini_80hz.c" | cut -d' ' -f1)
find_module() { for d in "$LOCAL/build" "$P"/prebuilt/*; do [ -f "$d/odin2mini_80hz.ko" ] && grep -qxF "KERNEL=\"$NOW\"" "$d/build.env" 2>/dev/null && grep -qxF "SRC=$SRC" "$d/build.env" && { echo "$d"; return; }; done; }
MOD=$(find_module)
if [ -z "$MOD" ]; then
    echo "There is no ready-made module for your Armada version, so it has to be built on this device."
    echo "That needs internet and about 5 GB of free space, and can take a while. Keep the charger connected."
    read -rp "Build it now? [y/N] " a </dev/tty; [[ $a = [yY]* ]] || stop "you chose not to build."
    bash "$P/rebuild.sh" || stop "the build failed, see above."
    MOD=$(find_module); [ -n "$MOD" ] || stop "the build finished but does not match this system."
fi
echo "module:  ${MOD/#$HOME/\~}"
echo "Your password is needed to install the startup service. Nothing shows while you type."
sudo bash "$P/system/install-root.sh" "$MOD" "$HOME" || stop "the system part failed, see above."

# Files in your home folder. Anything of yours that is replaced or changed is copied first.
B="$LOCAL/backup-$(date +%Y%m%d-%H%M%S)"
keep() { [ -f "$1" ] && { mkdir -p "$B" && cp -p "$1" "$B/" && echo "backup:  ${B/#$HOME/\~}/$(basename "$1")"; }; }
L="$C/gamescope/scripts/odin2mini.lcd.lua"; E="$C/gamescope-session-plus/sessions.d/steam"
mkdir -p "$(dirname "$L")" "$(dirname "$E")"
cmp -s "$P/session/odin2mini.lcd.lua" "$L" || { keep "$L"; cp "$P/session/odin2mini.lcd.lua" "$L" || stop "could not write $L"; }
if [ -f "$E" ]; then
    keep "$E"
    if grep -q '^# AYN Odin 2 Mini 40 fps mode' "$E"; then rm "$E"   # whole file written by an early version of mini40
    else sed -i '/^# >>> mini40/,/^# <<< mini40/d' "$E"; fi
fi
cat "$P/session/steam-block" >>"$E" || stop "could not write $E"
echo "ok: Game Mode settings"
[ -d "$HOME/homebrew/plugins" ] || echo "NOTE: without Decky Loader, 40 still works, but the slider also shows 16 and 80, and 40 is not labelled."
echo; echo "Installed. Please restart the device fully (not just Game Mode)."; echo "Log: $LOG"; sleep 0.2
