#!/bin/bash
# Loads the mini40 module at startup, only if this exact system matches what it was built for.
# If anything differs, or the last 3 starts ended in a crash, it does nothing and the screen stays stock 60 Hz.
# See what it decided with: journalctl -b -u odin2mini-80hz
D=/etc/odin2mini-80hz; S=/var/lib/odin2mini-80hz; T=$S/unconfirmed-starts; M=/sys/module/odin2mini_80hz; BL=/sys/bus/i2c/devices/3-0046/name
no() { echo "80 Hz mode is OFF: $1"; exit 0; }
LOGS=; [ -e $S/logs ] && LOGS=1   # the Logs switch in the plugin. Without it, only the reason for staying off is written.
ok() { [ -z "$CHECK$LOGS" ] || echo "ok: $1"; }
case "$1" in
confirm) [ -d $M ] && rm -f $T; exit 0;;   # only if it really ran, so the 3-crash lock lasts until install.sh is run again
check) CHECK=1;;
esac
. $D/build.env || no "not installed properly, $D/build.env is missing."
NOW="$(uname -r) $(uname -v)"
[ "$NOW" = "$KERNEL" ] || no "the system was updated, so a new module is needed. odin2mini-80hz-rebuild builds it in the background. Running: $NOW. Built for: $KERNEL."
ok "kernel $NOW"
MODEL=$(tr -d '\0' </sys/firmware/devicetree/base/model)
[ "$MODEL" = "AYN Odin 2 Mini" ] || no "this is not an AYN Odin 2 Mini (it says: $MODEL)."
ok "model $MODEL"
PANEL=$(tr '\0' ' ' 2>/dev/null </sys/firmware/devicetree/base/soc@0/display-subsystem@ae00000/dsi@ae96000/panel@0/compatible)
[ "$PANEL" = "boe,xm91080g " ] || no "unknown screen panel (${PANEL:-not found})."
ok "panel $PANEL"
echo "$SUM  $D/odin2mini_80hz.ko" | sha256sum -c --quiet 2>/dev/null || no "the module file is damaged or not the expected one."
ok "module file"
for i in {1..20}; do [ -e $BL ] && break; sleep 0.5; done   # early in startup the backlight may not be there yet
[ "$(cat $BL 2>/dev/null)" = odin2miniled ] || no "backlight not at the expected place ($(cat $BL 2>&1))."
ok "backlight"
L=$(python3 -I $D/btf.py msm_dsi_host dpu_hw_dither_cfg platform_device) || no "could not read the kernel layout."
while IFS= read -r w; do grep -qxF -- "$w" <<<"$L" || no "kernel layout differs, missing: $w"; done <<'W'
msm_dsi_host size 568
   32 pdev platform_device*
   528 lanes unsigned int
   532 format mipi_dsi_pixel_format
dpu_hw_dither_cfg size 96
   8 temporal_en u32
   12 c0_bitdepth u32
   28 matrix ?
   16 dev device
W
for s in msm_dsi_host_set_display_mode msm_dsi_host_enable dpu_hw_pp_setup_dither; do grep -q " $s\$" /proc/kallsyms || no "kernel function $s is missing."; done
ok "kernel layout and functions"
[ -n "$CHECK" ] && { echo "All checks passed."; exit 0; }
[ -d $M ] && { echo "Already loaded."; exit 0; }
mkdir -p $S; n=$(cat $T 2>/dev/null || echo 0)
[ "$n" -lt 3 ] || no "the last 3 starts ended in a crash or forced power-off. To retry, press the rebuild button in the Mini40 plugin, or run install.sh again."
echo $((n + 1)) >$T; sync $T
E=$(insmod $D/odin2mini_80hz.ko ${LOGS:+logs=1} 2>&1) || no "the module did not load: $E"
# After 2 minutes of running, or a normal shutdown, the start counts as good.
systemd-run --quiet --collect --on-active=120 /usr/bin/bash $D/load.sh confirm
[ -z "$LOGS" ] || echo "80 Hz mode is available."
