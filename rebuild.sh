#!/bin/bash
# Builds the module for the running Armada version. install.sh runs this when needed, and system/after-update.sh after an Armada update.
# No sudo. Needs internet and about 2 GB.
# To build somewhere else, for example on an SD card: bash rebuild.sh /path/to/folder   (then run install.sh)
set -eo pipefail
trap 'echo "Build stopped at line $LINENO. Logs, if any: $W/prep.log and $W/mod.log"' ERR
P="$(cd "$(dirname "$0")" && pwd)"; W="${1:-$HOME/.cache}/mini40-build"; OUT="${OUT:-$HOME/.local/share/mini40/build}"; V=$(. /etc/os-release; echo "$VERSION"); R=${V##*.}
[[ $R =~ ^[0-9a-f]{7,40}$ ]] || { echo "Cannot tell which Armada source this system was built from (version: $V)."; exit 1; }
command -v podman >/dev/null || { echo "podman is missing, it is needed for building."; exit 1; }
mkdir -p "$W/dl" "$W/mod80" "$OUT"; cd "$W"; W=$PWD; echo "Armada $V, kernel $(uname -r), building in $W"
case $W in *[[:space:]:]*) echo "Please use a folder without spaces or colons in its path."; exit 1;; esac
FREE=$(df -Pk . | awk 'NR==2{print int($4/1048576)}'); [ -e prepared-for ] || [ "$FREE" -ge 2 ] || { echo "Only $FREE GB free in $W, 2 GB is needed."; exit 1; }
podman image exists localhost/odin2mini-kbuild || podman build --cgroup-manager=cgroupfs --isolation=chroot -q -t localhost/odin2mini-kbuild - <<'C'
FROM registry.fedoraproject.org/fedora:44
RUN dnf -y -q --setopt=install_weak_deps=False install gcc make python3 patch flex bison bc perl-interpreter openssl openssl-devel elfutils-libelf-devel dwarves diffutils findutils hostname kmod xz && dnf clean all
C
if [ "$(cat prepared-for 2>/dev/null)" != "$R" ]; then
    rm -rf armada src; mkdir armada src
    curl -fL --progress-bar https://codeload.github.com/armada-os/armada/tar.gz/$R | tar xz -C armada --strip-components=1 --wildcards '*/packages/kernel/*'
    V=$(. armada/packages/kernel/BASE.env; echo $VERSION); echo "Downloading Linux $V"; case $V in *-rc*) echo "Test kernels are not supported by this script."; exit 1;; esac
    [ -f dl/linux-$V.tar.xz ] || curl -fL --progress-bar -o dl/linux-$V.tar.xz https://cdn.kernel.org/pub/linux/kernel/v${V%%.*}.x/linux-$V.tar.xz
    curl -fsSL https://cdn.kernel.org/pub/linux/kernel/v${V%%.*}.x/sha256sums.asc | grep " linux-$V.tar.xz\$" >dl/sum; (cd dl; sha256sum -c sum)
    # Large parts that building one module never reads are left out, unless one of Armada's patches changes them.
    SKIP=(); for d in drivers/gpu/drm/amd/include tools/testing tools/perf Documentation/translations; do
        grep -rqsE "^(\+\+\+|---) [ab]/$d/" armada/packages/kernel/patches || SKIP+=(--exclude="linux-$V/$d"); done
    tar xJf dl/linux-$V.tar.xz -C src --anchored "${SKIP[@]}" --strip-components=1; zcat /proc/config.gz >running.config
fi
cp "$P"/kernel/odin2mini_80hz.c mod80/; echo 'obj-m := odin2mini_80hz.o' >mod80/Makefile
cat >build.sh <<'I'
set -e; cd /w/src; PD=../armada/packages/kernel/patches
if [ ! -e .patched ]; then while IFS= read -r l; do set -- ${l%%#*}; [ -z "$1" ] || patch -p1 --batch --forward -F0 --no-backup-if-mismatch --quiet <$PD/$1 || { echo "Patch failed: $1"; exit 1; }; done <$PD/series
    cp ../running.config .config; make olddefconfig >/dev/null; nice make -j4 modules_prepare >/w/prep.log 2>&1; touch .patched; fi
make M=/w/mod80 KBUILD_MODPOST_WARN=1 modules >/w/mod.log 2>&1 || { cat /w/mod.log; exit 1; }
cd /w/mod80; pahole -C module odin2mini_80hz.ko | sed -n 's/.*size: \([0-9]*\),.*/\1/p' >size; strip --strip-debug -o out.ko odin2mini_80hz.ko; modinfo -F vermagic out.ko
I
podman run --rm --security-opt label=disable --cgroups=disabled --network=none -v $W:/w localhost/odin2mini-kbuild bash /w/build.sh
echo $R >prepared-for
[ "module size $(cat mod80/size)" = "$(python3 -I "$P/system/btf.py" module | head -1)" ] || { echo "Module layout does not match the running kernel. Not usable."; exit 1; }
[ "$(modinfo -F vermagic mod80/out.ko | cut -d' ' -f1)" = "$(uname -r)" ] || { echo "Kernel version does not match. Not usable."; exit 1; }
cp mod80/out.ko "$OUT/odin2mini_80hz.ko"
printf 'KERNEL="%s"\nSUM=%s\nSRC=%s\n' "$(uname -r) $(uname -v)" "$(sha256sum <"$OUT/odin2mini_80hz.ko" | cut -d' ' -f1)" "$(sha256sum <"$P/kernel/odin2mini_80hz.c" | cut -d' ' -f1)" >"$OUT/build.env"
echo "Built. If install.sh did not start this, run it now. You can delete $W afterwards."
