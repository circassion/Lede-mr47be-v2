# MR47BE V2 port — OpenWrt master (Lede column)

This directory holds the **real sources** of the Mercusys MR47BE V2 port for
the **OpenWrt master** tree (kernel 6.18.62). It is the companion of the
ImmortalWrt column: same device, same hardware port, different base tree.

## Contents

| Path | What it is |
|---|---|
| `build.sh` | Reproducible build: clone OpenWrt → copy the sources below → pin the feeds → `make defconfig` → `make -j` |
| `config.seed` | The `.config` the image is built from (target + packages) |
| `patches/0695-net-ethernet-qualcomm-ppe-resync-edma-rx-rings-after-uboot.patch` | Re-syncs the EDMA Rx ring state after the U-Boot handover — without it Linux reaps phantom Rx descriptors and never receives a frame (measured on the device: `wan`/`lan` RX = 0 while TX worked) |
| `feeds.conf` / `feeds.lock` | Feed URLs and the pinned feed revisions used by the verified build |
| `kernel-overrides/drivers/…` | Kernel files that are copied into the prepared kernel tree: QCA8084 PHY, 2.5G SerDes, PCS and the QCA8K clock driver |
| `package/network/mr47be-die-switch/` | QCA8084 switch-mode bring-up: flips the PHY to switch mode and keeps the DSA path disabled |
| `feeds/packages/net/mdio-tools/` | `mdio` with the `qca` bus object, needed to read/write the QCA8084 registers |
| `target/linux/qualcommbe/config-6.18` | Kernel config for this target |
| `target/linux/qualcommbe/dts/ipq5332-mr47be-v2.dts` | Device tree: ports, LEDs, PHY nodes, MDIO, PCIe |
| `target/linux/qualcommbe/image/ipq53xx.mk` | Image recipe (firmware layout, `sysupgrade`, factory image) |
| `target/linux/qualcommbe/ipq53xx/base-files/…` | Files copied into the rootfs: LED daemon, uci-defaults, hotplug handlers, Wi-Fi defaults, WAN diagnostics |

## Build

```sh
git clone https://github.com/circassion/Lede-mr47be-v2.git
cd Lede-mr47be-v2
./lede/build.sh
```

Output lands in `openwrt-mr47be/bin/targets/qualcommbe/ipq53xx/`.

`BASE_COMMIT` can be set to pin the base tree to a specific OpenWrt commit;
by default the current `master` is used and the feeds are pinned by
`feeds.lock`.

## Verified behaviour

Measured on the device with this tree:

| Function | Result |
|---|---|
| WAN (DHCP client) | link up, packets received |
| LAN 1 / 2 / 3 | link up, packets received |
| QCA8084 register read (`mdio … qca 0xc90f030`) | `0x00000010` — switch mode active |
| LuCI | `http://192.168.5.1` |
| Wi-Fi 5 / 6 GHz (QCN6274) | up, 2401.9 Mbit/s measured on 6 GHz |

## Notes that are easy to get wrong

* **The kernel files are copied into the prepared tree, not patched in.**
  The QCA8084 PHY driver, the 2.5G SerDes, the PCS and the QCA8K clock driver
  come from the ImmortalWrt column, where they are known to work with this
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
