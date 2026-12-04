# MR47BE V2 port — LEDE R26.12.1 (kernel 6.18.62)

This directory is the **reproducible source recipe** for the Mercusys MR47BE V2
image released from this repository.

It is built on **LEDE R26.12.1** (the `coolsnowwolf/lede` tree, kernel
6.18.62) with **opkg / `.ipk`** packages. The hardware port is the same one
used by the companion tree, but this recipe is the one that
produces the released LEDE image.

## Contents

| Path | What it is |
|---|---|
| `build.sh` | Reproducible build: clone LEDE at a pinned commit → copy the sources below → pin the feeds → `make defconfig` → `make -j` |
| `config.seed` | The `.config` the image is built from (target, packages, Vantage theme) |
| `patches/0695-net-ethernet-qualcomm-ppe-resync-edma-rx-rings-after-uboot.patch` | Re-syncs the EDMA Rx ring state after the U-Boot handover — without it Linux reaps phantom Rx descriptors and never receives a frame (measured on the device: `wan`/`lan` RX = 0 while TX worked) |
| `feeds.conf` / `feeds.lock` | Feed URLs and the pinned feed revisions used by the verified build |
| `kernel-overrides/drivers/…` | Kernel files copied into the prepared kernel tree: QCA8084 PHY, 2.5G SerDes, PCS and the QCA8K clock driver |
| `package/luci-vantage/` | Prebuilt Vantage theme and application collection (v1.2.2, no compile step) |
| `package/network/mr47be-die-switch/` | QCA8084 switch-mode bring-up: flips the PHY to switch mode and keeps the DSA path disabled |
| `feeds/packages/net/mdio-tools/` | `mdio` with the `qca` bus object, needed to read/write the QCA8084 registers |
| `feed-overrides/luci/…` | LuCI brand clean-up applied over the pinned feed: new APs suggest `MercuWRT`, the reconnect fallback host is `lede.lan` |
| `target/linux/qualcommbe/config-6.18` | Kernel config for this target |
| `target/linux/qualcommbe/dts/ipq5332-mr47be-v2.dts` | Device tree: ports, LEDs, PHY nodes, MDIO, PCIe |
| `target/linux/qualcommbe/image/ipq53xx.mk` | Image recipe (firmware layout, 10 MB kernel volume, `sysupgrade`, factory image) |
| `target/linux/qualcommbe/ipq53xx/base-files/…` | Files copied into the rootfs: first-boot cleanup, release normalisation, uci-defaults, Wi-Fi defaults and calibration, WAN diagnostics, SSH policy |

## Build

```sh
git clone https://github.com/circassion/Lede-mr47be-v2.git
cd Lede-mr47be-v2
./lede/build.sh
```

Output lands in `lede-mr47be/bin/targets/qualcommbe/ipq53xx/`.

`BASE_COMMIT` can be set to pin the base tree to a specific LEDE commit. LEDE
does not tag its releases, and the verified tree has no git metadata
(`version.buildinfo` says `unknown`), so the default is the last `master`
commit that still carries **Linux 6.18.62** — the kernel of the released
image (`d4dca1c7…`; the next commit bumps the tree to 6.18.64). The core
files of that commit match the verified tree byte for byte, apart from the
`REVISION` line this recipe sets itself. `VERSION_NUMBER` and `VERSION_CODE`
default to `24.10.5` and `R26.12.1`.

## Verified behaviour

Measured on the device with this tree:

| Function | Result |
|---|---|
| Firmware string | `LEDE 24.10.5 R26.12.1` |
| WAN (DHCP client) | lease, default route, ICMP and DNS working |
| LAN 1 / 2 / 3 | link up, client received a DHCP lease, NAT/hardware offload working |
| QCA8084 register read (`mdio … qca 0xc90f030`) | `0x00000010` — switch mode active |
| LuCI | `http://192.168.5.1`, Vantage theme served |
| Wi-Fi 2.4 / 5 / 6 GHz | `MercuWRT_2G` / `MercuWRT_5G` / `MercuWRT_6G` up simultaneously |
| Package manager | opkg (`.ipk`); `apk` is not available |

PPPoE packages (`ppp`, `ppp-mod-pppoe`, `kmod-pppoe`, `luci-proto-ppp`) are
installed, but the PPPoE path was not functionally tested on this line.

## Notes that are easy to get wrong

* **The kernel files are copied into the prepared tree, not patched in.**
  The QCA8084 PHY driver, the 2.5G SerDes, the PCS and the QCA8K clock driver
  come from the companion tree, where they are known to work with this
  board. `build.sh` therefore runs `make target/linux/prepare` first and then
  copies `kernel-overrides/` into the prepared kernel directory — copying them
  before `prepare` would have them overwritten by the tarball extraction.
* **The Ethernet path needs two separate pieces.** The kernel files bring in
  the QCA8084 switch-mode/SerDes/PCS driver, and the `mr47be-die-switch`
  package flips the PHY into switch mode at boot. Without the second one the
  PHY stays in its default mode and no packet is ever received on the copper
  ports, even though the links negotiate.
* **`mdio` needs the `qca` bus object.** The stock `mdio-tools` cannot reach
  the QCA8084 registers (`mdio BUS qca` is missing), so the switch-mode
  register write silently fails. The `feeds/packages/net/mdio-tools` entry
  carries the patched `mdio-tools` release that provides it.
* **The EDMA Rx ring needs an explicit resync.** U-Boot leaves the hardware
  producer/consumer indices and the Rx interrupt status behind, and the clock-level
  reset does not clear them. Linux then sees phantom Rx descriptors and never
  receives a frame. The `0695` patch zeroes the ring indices and clears the ring
  interrupt status while the rings are disabled.
* **The `mdio_clk_fixup` preinit stays disabled on this board.** The QCA8084 clock
  initialisation it performs runs before the `nss_cc_switch_core_clk` probe and
  starves it (`-EBUSY`), which leaves the QCA8084 MDIO bus unreachable and the
  Ethernet ports dead. The device tree therefore does not enable it.
* **The DSA driver is not required.** In this column QCA8386 is handled by the
  upstream `qca8k` driver, so the `mr47be-die.dsa` marker file is not
  installed and the DSA path stays disabled on purpose.
* **The kernel config does not refresh itself.** After changing
  `config-6.18`, delete `build_dir/…/linux-6.18.62/.config` (and `.config.prev`)
  before rebuilding, otherwise the old values are reused.
* **Device tree file names lie.** `ipq5332-mercusys-mr47be-v2.dts` is a stale
  backup — the live device tree is `ipq5332-mr47be-v2.dts`.
* **Backup files must live outside the patch directories.** A `*.bak` file left
  inside a patch directory is applied as a patch during the build and fails
  the whole kernel build.
* **No SSH key is published.** The image documents passwordless root login;
  `etc/init.d/mr47be-ssh` enforces it. Set
  `uci set mr47be.@mr47be[0].keep_password=1` and restart the service to keep a
  password instead. The per-device `authorized_keys` used during development is
  deliberately **not** part of this recipe.
* **LEDE has no release tags.** The base is pinned by commit, and
  `build.sh` sets `REVISION:=R26.12.1` explicitly because LEDE master ships it
  commented out.
