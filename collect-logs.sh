#!/bin/bash
# READ-ONLY. Gathers what is needed to debug mini40 into ~/mini40-report.txt. No sudo. Nothing is sent anywhere.
# Your user name and home folder are replaced, but look through the file before you post it.
O="$HOME/mini40-report.txt"; P="$(cd "$(dirname "$0")" && pwd)"
h() { echo; echo "== $1"; }
{
echo "mini40 report, $(date)"
h system; grep -E '^VERSION=' /etc/os-release; tr -d '\0' </sys/firmware/devicetree/base/model; echo; uname -r -v; uptime
echo "mini40 version: $(git -C "$P" rev-parse --short HEAD 2>/dev/null || echo unknown)"
h "module"; echo "Logs switch: $([ -e /var/lib/odin2mini-80hz/logs ] && echo on || echo "off, so screen switches are not recorded")"; cat /sys/module/odin2mini_80hz/initstate 2>&1; echo "limited colour now: $(cat /sys/module/odin2mini_80hz/parameters/limited_colour 2>&1)"; cat /etc/odin2mini-80hz/build.env 2>&1
echo "unconfirmed starts: $(cat /var/lib/odin2mini-80hz/unconfirmed-starts 2>/dev/null || echo 0)"
h "startup check, this start and the 2 before"; for b in 0 -1 -2; do echo "-- start $b"; journalctl -b $b -u odin2mini-80hz --no-pager -o short 2>&1 | tail -n 20; done
h "rebuild after an update"; cat /var/lib/odin2mini-80hz/rebuild.json 2>/dev/null; echo; journalctl -b -u odin2mini-80hz-rebuild --no-pager -o short 2>&1 | tail -n 20; tail -n 20 /var/lib/odin2mini-80hz/build.log 2>/dev/null
h "mode switches (module)"; journalctl -k -b --no-pager -o short | grep odin2mini_80hz | tail -n 60
h "screen and graphics errors"; journalctl -k -b --no-pager -o short | grep -iE 'underrun|dsi.*(error|timeout|fail)|gpu fault|hangcheck|offending' | tail -n 40
h "Game Mode"; journalctl -b --no-pager -o short | grep -E 'Got known display|gamescope.*(lua|script).*(err|fail)' | tail -n 8
for p in $(pgrep -x steam); do tr '\0' '\n' <"/proc/$p/environ" 2>/dev/null | grep -E '^(ODIN2MINI_80HZ|CUSTOM_REFRESH_RATES|DRM_MODE|STEAM_DISPLAY_REFRESH_LIMITS)='; done
h "Steam's frame limit changes"; cat "$HOME"/.local/share/Steam/logs/steamui_system{.previous,}.txt 2>/dev/null | grep -E 'app target framerate|mode changed|Settings profile change' | tail -n 60
h "Decky plugin"; ls -l "$HOME/homebrew/plugins/mini40" "$HOME/homebrew/plugins/mini40/dist" 2>&1; journalctl -b -u plugin_loader --no-pager -o short | grep -i mini40 | tail -n 10; ls "$HOME/homebrew/plugins" 2>/dev/null
grep -F '[mini40]' "$HOME"/.local/share/Steam/logs/console_log.txt 2>/dev/null | tail -n 20
h "settings files"; for f in "$HOME"/.config/gamescope/scripts/*.lua "$HOME"/.config/environment.d/*.conf "$HOME/.config/gamescope-session-plus/sessions.d/steam"; do [ -f "$f" ] && { echo "-- $f"; cat "$f"; }; done
h "last install"; cat "$HOME/mini40-install.log" 2>&1
} 2>&1 | sed -E "s#$HOME#~#g; s#\b$USER\b#user#g" >"$O"
echo "Saved to $O"
