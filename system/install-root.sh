#!/bin/bash
# The part of install.sh that needs root. install.sh runs it with sudo: install-root.sh <folder with module> <user's home>
set -e
[ "$(id -u)" = 0 ] && [ -f "$1/odin2mini_80hz.ko" ] && [ -d "$2" ] || { echo "Please run install.sh instead."; exit 1; }
P="$(cd "$(dirname "$0")/.." && pwd)"; D=/etc/odin2mini-80hz; G="$2/homebrew/plugins"; NEW=; [ -d $D ] || NEW=1
install -d -m 755 $D
install -m 755 "$P/system/load.sh" $D/; install -m 644 "$P/system/btf.py" "$1/build.env" "$1/odin2mini_80hz.ko" $D/
R=$(bash $D/load.sh check); echo "$R"
if [ "$(tail -n1 <<<"$R")" != "All checks passed." ]; then
    [ -n "$NEW" ] && rm -r $D   # on an update the files stay: load.sh makes the same checks and keeps the mode off
    exit 1
fi
rm -f /var/lib/odin2mini-80hz/unconfirmed-starts
install -m 644 "$P/system/odin2mini-80hz.service" /etc/systemd/system/
systemctl daemon-reload; systemctl enable --quiet odin2mini-80hz.service; echo "ok: startup service"
if [ -d "$G" ]; then
    rm -rf "$G/odin2mini-40fps" "$G/mini40"; install -d "$G/mini40/dist"   # the first name was used by an early version
    install -m 644 "$P/plugin/dist/index.js" "$G/mini40/dist/"; install -m 644 "$P"/plugin/{plugin.json,main.py} "$G/mini40/"
    install -m 644 "$P/plugin/package.json" "$G/mini40/"   # last: this holds the version
    echo "ok: Decky plugin"
fi
