#!/bin/bash
# Installs this copy of mini40 over an older one. The Decky plugin runs it as root from a fresh download: update.sh <user> <home>
# The last line printed is what the plugin shows if this fails.
[ "$(id -u)" = 0 ] && id -u "$1" >/dev/null 2>&1 && [ -d "$2" ] || { echo "Please use the update button in the plugin, or install.sh."; exit 1; }
P="$(cd "$(dirname "$0")/.." && pwd)"; NOW="$(uname -r) $(uname -v)"
SRC=$(sha256sum <"$P/kernel/odin2mini_80hz.c" | cut -d' ' -f1); MOD=
# A module counts only if it was built for this kernel, from this source: a ready-made one, or the one already installed.
for d in "$P"/prebuilt/* /etc/odin2mini-80hz; do
    [ -f "$d/odin2mini_80hz.ko" ] && grep -qxF "KERNEL=\"$NOW\"" "$d/build.env" 2>/dev/null && grep -qxF "SRC=$SRC" "$d/build.env" && { MOD=$d; break; }
done
[ -n "$MOD" ] || { echo "Nothing was changed. This version has no ready-made module for your Armada version, so it needs install.sh. See the README."; exit 1; }
echo "module: $MOD"
T=$(mktemp -d); trap 'rm -r "$T"' EXIT; cp "$MOD/odin2mini_80hz.ko" "$MOD/build.env" "$T/"
# The plugin's version file is written last, so a failed update is offered again.
runuser -u "$1" -- env HOME="$2" bash "$P/session/install-session.sh" || { echo "The Game Mode settings could not be updated."; exit 1; }
O=$(bash "$P/system/install-root.sh" "$T" "$2" 2>&1) || { echo "$O"; exit 1; }
echo "$O"
