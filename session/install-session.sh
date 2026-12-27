#!/bin/bash
# Puts mini40's Game Mode settings in your home folder. Used by install.sh and by the Decky plugin's updates. No sudo.
# Anything of yours that is replaced or changed is copied to ~/.local/share/mini40 first.
[ "$(id -u)" != 0 ] || { echo "This part must not run as root."; exit 1; }
P="$(cd "$(dirname "$0")/.." && pwd)"; C="$HOME/.config"; B="$HOME/.local/share/mini40/backup-$(date +%Y%m%d-%H%M%S)"
keep() { mkdir -p "$B" && cp -p "$1" "$B/" && echo "backup:  ${B/#$HOME/\~}/$(basename "$1")"; }
L="$C/gamescope/scripts/odin2mini.lcd.lua"; E="$C/gamescope-session-plus/sessions.d/steam"
mkdir -p "$(dirname "$L")" "$(dirname "$E")" || exit 1
if ! cmp -s "$P/session/odin2mini.lcd.lua" "$L"; then
    [ ! -f "$L" ] || keep "$L" || exit 1
    cp "$P/session/odin2mini.lcd.lua" "$L" || { echo "could not write $L"; exit 1; }
fi
# The settings are one marked block. If it is already the same, nothing is written.
if [ "$(sed -n '/^# >>> mini40/,/^# <<< mini40/p' "$E" 2>/dev/null)" != "$(cat "$P/session/steam-block")" ]; then
    if [ -f "$E" ]; then
        keep "$E" || exit 1
        if grep -q '^# AYN Odin 2 Mini 40 fps mode' "$E"; then rm "$E"   # whole file written by an early version of mini40
        else sed -i '/^# >>> mini40/,/^# <<< mini40/d' "$E"; fi
    fi
    cat "$P/session/steam-block" >>"$E" || { echo "could not write $E"; exit 1; }
fi
echo "ok: Game Mode settings"
