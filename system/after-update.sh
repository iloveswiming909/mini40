#!/bin/bash
# Runs at every startup, as root. If the module does not fit the running system any more, usually because Armada was updated,
# it builds one that does, in the background, and installs it. The Decky plugin shows the progress and offers the restart.
# The plugin's rebuild button starts it too, after leaving the file rebuild-requested. Then it builds even if the module fits.
# See what it did with: journalctl -b -u odin2mini-80hz-rebuild     The build's own log: /var/lib/odin2mini-80hz/build.log
D=/etc/odin2mini-80hz; S=/var/lib/odin2mini-80hz; SRCD=$D/source; ST=$S/rebuild.json; TRY=$S/rebuild-failures; MAX=3; NEED_GB=2
NOW="$(uname -r) $(uname -v)"; BOOT=$(cat /proc/sys/kernel/random/boot_id)
SRC=$(sha256sum <$SRCD/kernel/odin2mini_80hz.c | cut -d' ' -f1); KEY=$(sha256sum <<<"$NOW $SRC" | cut -c1-16); KEEP=$S/modules/$KEY
mkdir -p $S/modules
say() {   # state, text for the plugin's page
    echo "$1: $2"; python3 -I -c 'import json,sys; json.dump(dict(zip(("state","text","boot"),sys.argv[1:])),sys.stdout)' "$1" "$2" "$BOOT" >$ST.new && mv $ST.new $ST
}
fits() { [ -f "$1/odin2mini_80hz.ko" ] && grep -qxF "KERNEL=\"$NOW\"" "$1/build.env" 2>/dev/null && grep -qxF "SRC=$SRC" "$1/build.env" &&
         grep -qxF "SUM=$(sha256sum <"$1/odin2mini_80hz.ko" | cut -d' ' -f1)" "$1/build.env"; }
use() {   # installs a module that fits. If the other startup checks refuse it, the old files come back.
    local B=$S/previous R; rm -rf $B; mkdir $B; cp -p $D/odin2mini_80hz.ko $D/build.env $B/ 2>/dev/null
    install -m 644 "$1/odin2mini_80hz.ko" "$1/build.env" $D/; sync $D/*
    R=$(bash $D/load.sh check | tail -n1)
    if [ "$R" != "All checks passed." ]; then cp -p $B/* $D/ 2>/dev/null; echo "$MAX" >$TRY.$KEY; say failed "The new module was built, but a startup check refused it: $R"; exit 1; fi
    rm -f $S/unconfirmed-starts $TRY.*; say ready "The 40 fps mode is ready for this Armada version. Restart to use it."; exit 0
}
WHY="Armada or mini40 was updated."; REDO=
if [ -e $S/rebuild-requested ]; then rm -f $S/rebuild-requested $TRY.*; WHY="You asked for a rebuild."; fits $D && { REDO=1; MAX=1; }; fi
if [ -z "$REDO" ] && fits $D; then
    grep -qs "\"ready\".*$BOOT" $ST || rm -f $ST   # "restart to use it" is only true until that restart
    mkdir -p $KEEP; cp $D/odin2mini_80hz.ko $D/build.env $KEEP/; [ ! -e $S/logs ] || echo "The module fits this system."; exit 0
fi
[ -n "$REDO" ] && echo "Rebuilding on request." || echo "The module does not fit this system. Running: $NOW"
[ -z "$REDO" ] && fits $KEEP && use $KEEP     # built earlier, for example when going back to the previous Armada version
while :; do
    n=$(cat $TRY.$KEY 2>/dev/null || echo 0)
    [ "$n" -lt $MAX ] || [ -z "$REDO" ] || { rm -f $TRY.*; say failed "The rebuild did not work. The module you already had is still installed."; exit 1; }
    [ "$n" -lt $MAX ] || { say failed "Building the 40 fps mode for this Armada version did not work. The screen stays at the normal 60 Hz."; exit 1; }
    WAS=
    while :; do   # wait until it can build without draining the battery or filling the storage
        B=/sys/class/power_supply/battery; F=$(df -Pk $S | awk 'NR==2{print int($4/1048576)}')
        if [ "$(cat $B/status 2>/dev/null)" = Discharging ] && [ "$(cat $B/capacity)" -lt 40 ]; then W="$WHY Connect the charger to rebuild the 40 fps mode."
        elif [ "$F" -lt $NEED_GB ]; then W="$WHY Rebuilding the 40 fps mode needs $NEED_GB GB of free storage, and there is $F GB."
        elif ! curl -fsI --max-time 20 -o /dev/null https://github.com; then W="$WHY Rebuilding the 40 fps mode needs internet."
        else break; fi
        [ "$W" = "$WAS" ] || say waiting "$W"; WAS=$W; sleep 60
    done
    say building "$WHY Rebuilding the 40 fps mode in the background, which can take a while."
    rm -rf $S/out; mkdir $S/out
    OUT=$S/out timeout 3h bash $SRCD/rebuild.sh $S >$S/build.log 2>&1; r=$?
    rm -rf $S/mini40-build   # the unpacked kernel source, it is large
    if [ $r = 0 ] && fits $S/out; then rm -rf $KEEP; cp -r $S/out $KEEP; ls -dt $S/modules/* | tail -n +5 | xargs -r rm -r; use $KEEP; fi
    echo "Build failed ($r):"; tail -n 15 $S/build.log; echo $((n + 1)) >$TRY.$KEY
    [ $((n + 1)) -ge $MAX ] || { say waiting "The rebuild did not work. Trying again in 10 minutes."; sleep 600; }
done
