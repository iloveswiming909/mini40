#!/bin/bash
# The part of install.sh that needs root. install.sh runs it with sudo: install-root.sh <folder with module> <user's home>
# With "none" as the folder, the installed module stays and the rebuild service makes the new one.
set -e
[ "$(id -u)" = 0 ] && { [ -f "$1/odin2mini_80hz.ko" ] || [ "$1" = none -a -f /etc/odin2mini-80hz/build.env ]; } && [ -d "$2" ] || { echo "Please run install.sh instead."; exit 1; }
P="$(cd "$(dirname "$0")/.." && pwd)"; D=/etc/odin2mini-80hz; G="$2/homebrew/plugins"; NEW=; [ -d $D ] || NEW=1
systemctl stop odin2mini-80hz-rebuild.service 2>/dev/null || true
install -d -m 755 $D $D/source/kernel $D/source/system
install -m 755 "$P/system/load.sh" "$P/system/after-update.sh" $D/; install -m 644 "$P/system/btf.py" $D/
# What a rebuild needs, so it does not depend on the downloaded folder still being there.
install -m 644 "$P/rebuild.sh" $D/source/; install -m 644 "$P/kernel/odin2mini_80hz.c" $D/source/kernel/; install -m 644 "$P/system/btf.py" $D/source/system/
if [ "$1" = none ]; then R="All checks passed."; echo "The module will be built in the background."
else install -m 644 "$1/build.env" "$1/odin2mini_80hz.ko" $D/; R=$(bash $D/load.sh check); echo "$R"; fi
if [ "$(tail -n1 <<<"$R")" != "All checks passed." ]; then
    [ -n "$NEW" ] && rm -r $D   # on an update the files stay: load.sh makes the same checks and keeps the mode off
    exit 1
fi
rm -f /var/lib/odin2mini-80hz/unconfirmed-starts
install -m 644 "$P"/system/odin2mini-80hz{,-rebuild}.service /etc/systemd/system/
systemctl daemon-reload; systemctl enable --quiet odin2mini-80hz.service odin2mini-80hz-rebuild.service; echo "ok: startup services"
if [ -d "$G" ]; then
    rm -rf "$G/odin2mini-40fps" "$G/mini40"; install -d "$G/mini40/dist"   # the first name was used by an early version
    install -m 644 "$P/plugin/dist/index.js" "$G/mini40/dist/"; install -m 644 "$P"/plugin/{plugin.json,main.py} "$G/mini40/"
    install -m 644 "$P/plugin/package.json" "$G/mini40/"   # last: this holds the version
    echo "ok: Decky plugin"
fi
systemctl start --no-block odin2mini-80hz-rebuild.service   # does nothing if the module already fits
