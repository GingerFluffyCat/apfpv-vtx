# Ready-to-use greg APFPV 10.2 image (SSC338Q / EMAX-Wyvern, 8822cu NOR)

A flashable snapshot of the air unit these scripts target — captured bit-for-bit
from a working VTX (imx415 sensor, ssc338q SoC). The **base OS (kernel + rootfs)
is byte-identical to sickgreg's APFPV 10.2**; all the APFPV config this repo
applies lives in the **overlay** (`mtd4 rootfs_data`), which is shipped
separately so you can choose a clean base or the fully-configured snapshot.

## Downloads — see the [latest release](https://github.com/GingerFluffyCat/apfpv-vtx/releases)

| Asset | What it is |
|-------|-----------|
| `ssc338q_fpv_wyvern-8822cu-nor_greg-10.2.tgz` | **Clean greg 10.2 base** (uImage + rootfs.squashfs + md5sums) — flash this, then apply the repo scripts. |
| `overlay-apfpv-config-*.bin` | The **APFPV-configured overlay** (`mtd4`) — optional; flash it to get the exact working `/etc` + `/usr` config in one shot. |
| `mtd0-boot.bin`, `mtd1-env.bin` | Bootloader + U-Boot env, for a complete bit-exact restore. |
| `RELEASE-MD5SUMS` | Checksums for all of the above. |

> ⚠ Flashing NOR is how you brick a board if the wrong image goes to the wrong
> partition. The images here are the exact partition contents of a working
> ssc338q/imx415 unit — do **not** flash them to a different SoC/sensor board.

## Partition map (this board)

```
mtd0  boot          256K
mtd1  env            64K
mtd2  kernel          2M   <- uImage.ssc338q
mtd3  rootfs          8M   <- rootfs.squashfs.ssc338q  (read-only squashfs)
mtd4  rootfs_data   5.8M   <- the overlay: ALL persistent /etc + /usr config
```

## Flashing

**Option A — clean greg 10.2, then apply the scripts (recommended).**
Flash the base with OpenIPC's updater / `sysupgrade`, then run the repo's
`vtx-apply-wlan-channel.sh` / `vtx-osd-mode.sh` / `vtx-aalink-udp` as needed.

**Option B — restore the exact working snapshot (base + config).**
Use `flash-restore.sh` (PC-side, over SSH). It pushes the images and `flashcp`s
each partition. It will NOT flash without an explicit confirmation:

```sh
# from this image/ folder, with the release assets downloaded here:
CONFIRM=yes ./flash-restore.sh full   192.168.0.1   # base + overlay (exact snapshot)
CONFIRM=yes ./flash-restore.sh base   192.168.0.1   # clean greg 10.2 only
CONFIRM=yes ./flash-restore.sh config 192.168.0.1   # overlay (config) only
```

`config` is the useful one for undoing a bad `/etc` change (e.g. an encoder tweak
gone wrong): it rewrites `mtd4` to this snapshot, restoring the exact `/etc` +
`/usr` state, without touching the kernel/rootfs.

## Notes

- The overlay carries this unit's config, including the default `OpenIPC` /
  `12345678` Wi-Fi credentials and the current channel/tuning — change them after
  flashing if needed.
- Login is `root` / `12345`. Host key regenerates on each flash (the scripts
  discover it automatically).
