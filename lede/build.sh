#!/usr/bin/env bash
#
# Reproducible build for the Mercusys MR47BE V2 (IPQ5332) — OpenWrt master (Lede).
#
# The image is built from the OpenWrt master tree with the MR47BE sources
# that live in this directory.
#
# Usage:
#   ./lede/build.sh
#   WORK=/path/to/work JOBS=8 ./lede/build.sh
#   BASE_COMMIT=<sha> ./lede/build.sh
#
set -euo pipefail

OPENWRT_REPO="${OPENWRT_REPO:-https://github.com/openwrt/openwrt.git}"
BASE_COMMIT="${BASE_COMMIT:-}"          # empty = current master
WORK="${WORK:-$PWD/openwrt-mr47be}"
JOBS="${JOBS:-$(nproc)}"
VERSION_NUMBER="${VERSION_NUMBER:-v400}"
VERSION_CODE="${VERSION_CODE:-mr47be-V2}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="target/linux/qualcommbe"

log() { printf '\n==> %s\n' "$*"; }

# ---------------------------------------------------------------- 1) agac
if [ ! -d "$WORK/.git" ]; then
	log "OpenWrt klonlaniyor: $WORK"
	git clone --filter=blob:none "$OPENWRT_REPO" "$WORK"
fi

cd "$WORK"
if [ -n "$BASE_COMMIT" ]; then
	log "Pinned commit'e geciliyor: $BASE_COMMIT"
	git fetch origin "$BASE_COMMIT" 2>/dev/null || true
	git checkout --detach "$BASE_COMMIT"
else
	log "OpenWrt master kullaniliyor"
	git fetch origin master
	git checkout master
	git pull --ff-only || true
fi

# ------------------------------------------------- 2) MR47BE dosyalari
log "MR47BE dosyalari kopyalaniyor"
mkdir -p "$TARGET/dts" "$TARGET/image" "$TARGET/ipq53xx/base-files" \
         package/network/mr47be-die-switch \
         feeds/packages/net/mdio-tools/patches

mkdir -p "$TARGET/patches-6.18"
cp -f "$HERE"/patches/*.patch                 "$TARGET/patches-6.18/"

cp -f "$HERE/$TARGET/config-6.18"              "$TARGET/config-6.18"
cp -f "$HERE/$TARGET/dts/ipq5332-mr47be-v2.dts" "$TARGET/dts/"
cp -f "$HERE/$TARGET/image/ipq53xx.mk"          "$TARGET/image/"
cp -rf "$HERE/$TARGET/ipq53xx/base-files/."     "$TARGET/ipq53xx/base-files/"

# QCA8084 switch-mode bring-up (paket)
cp -f "$HERE"/package/network/mr47be-die-switch/Makefile \
      package/network/mr47be-die-switch/Makefile
rm -rf package/network/mr47be-die-switch/files
cp -rf "$HERE"/package/network/mr47be-die-switch/files \
      package/network/mr47be-die-switch/files

# mdio register access for the QCA8084 PHY (feed paketi)
cp -f "$HERE"/feeds/packages/net/mdio-tools/Makefile \
      feeds/packages/net/mdio-tools/Makefile
cp -f "$HERE"/feeds/packages/net/mdio-tools/patches/100-qca8084-atomic.patch \
      feeds/packages/net/mdio-tools/patches/

# ------------------------------------------------------------ 3) feeds
log "Feeds guncelleniyor (pinned revisions)"
cp -f "$HERE/feeds.conf" feeds.conf
./scripts/feeds update -a
while read -r name url rev; do
	[ -n "${name:-}" ] || continue
	case "$name" in \#*) continue ;; esac
	log "  - $name @ $rev"
	if ! git -C "feeds/$name" cat-file -e "${rev}^{commit}" 2>/dev/null; then
		git -C "feeds/$name" fetch origin "$rev"
	fi
	git -C "feeds/$name" checkout --detach "$rev"
done < "$HERE/feeds.lock"
# "install -a" is required: without it the packages feed is only partially linked.
./scripts/feeds install -a

# ------------------------------------------------- 4) yapilandirma
log "config.seed uygulaniyor ve make defconfig calistiriliyor"
cp -f "$HERE/config.seed" .config
make defconfig

# ------------------------------- 5) kernel override dosyalari (QCA8K/PHY)
log "Kernel hazirlaniyor (override dosyalari icin)"
make target/linux/prepare

log "QCA8084 / NSSCC kernel dosyalari yerlestiriliyor"
KDIR=$(ls -d build_dir/target-*/linux-qualcommbe_ipq53xx/linux-* 2>/dev/null | head -1)
if [ -z "$KDIR" ]; then
	echo "kernel dizini bulunamadi" >&2
	exit 1
fi
echo "  kernel: $KDIR"
for f in $(cd "$HERE/kernel-overrides" && find . -type f); do
	mkdir -p "$KDIR/$(dirname "$f")"
	cp -f "$HERE/kernel-overrides/$f" "$KDIR/$f"
	echo "  - ${f#./}"
done

# ------------------------------------------------------------ 6) derleme
log "Derleme: nice -n 5 make -j$JOBS"
nice -n 5 make -j"$JOBS" V=s \
	VERSION_NUMBER="$VERSION_NUMBER" \
	VERSION_CODE="$VERSION_CODE"

log "Cikti: $WORK/bin/targets/qualcommbe/ipq53xx/"
ls -la "$WORK/bin/targets/qualcommbe/ipq53xx/" | grep mr47be || true
