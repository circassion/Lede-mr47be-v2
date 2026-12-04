#!/usr/bin/env bash
#
# Reproducible build for the Mercusys MR47BE V2 (IPQ5332) on LEDE R26.12.1.
#
# Base tree: coolsnowwolf/lede (the LEDE/Lean tree), kernel 6.18.62, opkg.
# This directory holds the device port; the script clones the base tree,
# overlays the port, pins the feeds and builds the image.
#
# Usage:
#   ./lede/build.sh
#   WORK=/path/to/work JOBS=8 ./lede/build.sh
#   BASE_COMMIT=<sha> ./lede/build.sh
#
set -euo pipefail

OPENWRT_REPO="${OPENWRT_REPO:-https://github.com/coolsnowwolf/lede.git}"
# LEDE does not tag its releases and the verified tree carries no git metadata
# (its version.buildinfo says "unknown").  This is the last master commit that
# still carries Linux 6.18.62, the kernel of the released image; the next
# commit bumps the tree to 6.18.64.
BASE_COMMIT="${BASE_COMMIT:-d4dca1c7bc996e85747c9eedc66a541499a14876}"
WORK="${WORK:-$PWD/lede-mr47be}"
JOBS="${JOBS:-$(nproc)}"
VERSION_NUMBER="${VERSION_NUMBER:-24.10.5}"
VERSION_CODE="${VERSION_CODE:-R26.12.1}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="target/linux/qualcommbe"

log() { printf '\n==> %s\n' "$*"; }

# ---------------------------------------------------------------- 1) agac
if [ ! -d "$WORK/.git" ]; then
	log "LEDE agaci klonlaniyor: $WORK"
	git clone --filter=blob:none "$OPENWRT_REPO" "$WORK"
fi

cd "$WORK"
log "Pinned commit'e geciliyor: $BASE_COMMIT"
git fetch origin "$BASE_COMMIT" 2>/dev/null || true
git checkout --detach "$BASE_COMMIT"

# LEDE master ships with REVISION commented out; the verified image uses the
# R26.12.1 revision string.
sed -i 's|^# REVISION:=x|REVISION:=R26.12.1|' include/version.mk

# ------------------------------------------------- 2) MR47BE dosyalari
log "MR47BE dosyalari kopyalaniyor"
mkdir -p "$TARGET/dts" "$TARGET/image" "$TARGET/ipq53xx/base-files" \
         package/network/mr47be-die-switch

mkdir -p "$TARGET/patches-6.18"
cp -f "$HERE"/patches/*.patch                 "$TARGET/patches-6.18/"

cp -f "$HERE/$TARGET/config-6.18"               "$TARGET/config-6.18"
cp -f "$HERE/$TARGET/dts/ipq5332-mr47be-v2.dts" "$TARGET/dts/"
cp -f "$HERE/$TARGET/image/ipq53xx.mk"          "$TARGET/image/"
cp -rf "$HERE/$TARGET/ipq53xx/base-files/."     "$TARGET/ipq53xx/base-files/"

# Vantage theme (prebuilt package, no compile step)
rm -rf package/luci-vantage
cp -rf "$HERE/package/luci-vantage" package/luci-vantage

# QCA8084 switch-mode bring-up (paket)
cp -f "$HERE"/package/network/mr47be-die-switch/Makefile \
      package/network/mr47be-die-switch/Makefile
rm -rf package/network/mr47be-die-switch/files
cp -rf "$HERE"/package/network/mr47be-die-switch/files \
      package/network/mr47be-die-switch/files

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

# mdio register access for the QCA8084 PHY (feed paketi).  The feed is cloned
# by "feeds update" above, so the override is copied afterwards.
mkdir -p feeds/packages/net/mdio-tools/patches
cp -f "$HERE"/feeds/packages/net/mdio-tools/Makefile \
      feeds/packages/net/mdio-tools/Makefile
cp -f "$HERE"/feeds/packages/net/mdio-tools/patches/100-qca8084-atomic.patch \
      feeds/packages/net/mdio-tools/patches/

# Brand clean-up in the LuCI feed: the UI must not advertise an upstream
# vendor name.  The overrides are copied over the pinned feed checkout.
log "LuCI marka dosyalari uygulaniyor"
if [ -d "$HERE/feed-overrides" ]; then
	(cd "$HERE/feed-overrides" && find . -type f) | while read -r f; do
		mkdir -p "feeds/$(dirname "$f")"
		cp -f "$HERE/feed-overrides/$f" "feeds/$f"
		echo "  - ${f#./}"
	done
fi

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
