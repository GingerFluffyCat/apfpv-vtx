# apfpv-vtx

VTX-side scripts for the **APFPV** ground-station setup — the air-unit half of
[PixelPilot](https://github.com/GingerFluffyCat/PixelPilot) (Android) and the
[PC ground station](https://github.com/GingerFluffyCat/apfpv-pc-groundstation).

Four **independent** tools — run only the ones you want:

| Tool | What it does | Run it if… |
|------|--------------|-----------|
| `vtx-apply-wlan-channel.sh` | Wi-Fi **band/channel** fix (core `adapter`) + the channel UI | you want 20 MHz on ch36 or 40 MHz on ch36–40 to work |
| `vtx-apply-webui-extras.sh` | Extra **web UI** tuning (LQ consideration, retry sliders, MCS caps, throughput, video, CPU-OC, serial…) | you want the tuning dashboard |
| `vtx-osd-mode.sh` | Switch OSD to **ground mode** (clean video + MSP forwarding) | you want ground-drawn OSD, raw recording, voice alerts |
| `vtx-aalink-udp/` | Push aalink stats to the ground station over UDP | you want the aalink status line on the ground |

They are **not** a required sequence and they do **not** force a channel or
bandwidth on you. Each is re-appliable after a reflash.

### The two web-UI scripts compose

The dashboard page ships identically in both `apply` scripts and **feature-detects
which backend it finds**, so they compose in any order:

| You run | You get |
|---------|---------|
| `vtx-apply-wlan-channel.sh` only | channel-only dashboard (bands/channel) |
| `vtx-apply-webui-extras.sh` only | extras-only dashboard (tuning controls) |
| **both** | the **full** dashboard |

Want both? Run both. Only want the tuning UI? Run just the extras script and skip
the band/channel fix. Only want working ch36 at 20/40 MHz? Run just the first.

> **The Wi-Fi fix just enables those channels.** It makes the AP come up
> correctly for **20 MHz on ch36** and **40 MHz on ch36–40** — on stock greg the
> AP silently falls back to 20 MHz / refuses those HT40+VHT pairings, so they
> don't work. If you don't need those specific channels, skip it and keep the
> stock image with its full channel list. The OSD-ground and aalink tools work
> either way.

## Start from greg APFPV 10.2

These assume a VTX already flashed with **sickgreg's APFPV 10.2** image (the
8812eu + hostapd "Access-Point FPV" build). Flash that first and confirm `wlan0`
comes up and video streams, then apply whichever scripts you need on top.

A **ready-to-use, flashable greg 10.2 image** for this exact board (ssc338q /
imx415) is published on the [Releases page](https://github.com/GingerFluffyCat/apfpv-vtx/releases),
with a clean base and an optional fully-configured overlay — see
[`image/`](image/) for what's in it and how to flash / restore.

## Setting the VTX address & running the scripts

Default addresses (APFPV AP mode): the **VTX is `192.168.0.1`** and the **ground
station / VRX (reception) is `192.168.0.10`**. Every script takes the VTX address
as a parameter — via the `VTX=` env var (all scripts), and `vtx-osd-mode.sh` also
accepts it positionally — and the ground-station address via `GS_IP=` (default
`192.168.0.10`). You only need to override these if your setup differs.

```sh
VTX=192.168.0.1 ./vtx-apply-wlan-channel.sh apply
VTX=192.168.0.1 ./vtx-apply-webui-extras.sh apply
VTX=192.168.0.1 ./vtx-osd-mode.sh ground
./vtx-osd-mode.sh ground 192.168.0.1            # positional form
```

**Running from a PC (default).** The scripts drive the VTX over SSH using
PuTTY's `plink`/`pscp`. Override the binaries if yours live elsewhere or you're
on Linux/macOS:

```sh
PLINK=/usr/bin/ssh PSCP=/usr/bin/scp VTX=192.168.0.1 ./vtx-osd-mode.sh ground
```

The host key is **discovered** on first contact (each reflash regenerates the
board's dropbear key), so no fingerprint is pinned. Login is `root` / `12345`
(override with `VTX_PASS=`).

**Running on the VTX directly (alternative).** You can also copy a script to the
air unit and run it locally over SSH — handy if you don't have PuTTY:

```sh
scp vtx-osd-mode.sh root@192.168.0.1:/tmp/
ssh root@192.168.0.1 'sh /tmp/vtx-osd-mode.sh ground'   # 'ground' acts on this board
```

(The scripts are POSIX `sh`-compatible for the on-board busybox shell.)

---

## 1a. Wi-Fi band/channel fix + channel UI — `vtx-apply-wlan-channel.sh`

Enables **20 MHz on ch36** and **40 MHz on ch36–40** (does **not** touch OSD/video). Pushes:

- `vtx-wlan-webui/adapter` — the core fix: per-channel VHT80 center-frequency
  index (without it hostapd rejects 80 MHz — "Wrong coupling between HT and
  VHT"), correct HT40± secondary side (without it hostapd silently falls back to
  20 MHz), and `[MAX-AMSDU-7935]` (the A-MSDU capability the dongle
  de-aggregates).
- `aalinkFPV-channel.cgi`, `aalinkFPV-channel-troubleshoot.cgi`,
  `aalinkFPV-wlan.cgi` — the channel/bandwidth + SSID/pass backends, plus the
  shared dashboard (`aalinkFPV.cgi`) and the menu link (`p/header.cgi`).

```sh
./vtx-apply-wlan-channel.sh trust    # accept the (post-reflash) host key once
./vtx-apply-wlan-channel.sh apply    # push files + restart networking
./vtx-apply-wlan-channel.sh status
```

Then set channel/bandwidth from **http://<vtx>/cgi-bin/aalinkFPV.cgi** — the web
UI writes `wlanbw` via `fw_setenv`, so a manual 20/40/80 MHz choice is preserved
across reboots.

## 1b. Extra web UI tuning — `vtx-apply-webui-extras.sh`

The rest of the dashboard, **no Wi-Fi band/channel change**.
Pushes:

- `aalinkFPV-conf.cgi` — **LQ Consideration** (MCS source), the **two retry-limit
  sliders**, MCS caps, link-resilience / throughput, focus mode.
- `aalinkFPV-video.cgi`, `aalinkFPV-cpu-oc.cgi`, `aalinkFPV-serial.cgi`,
  `aalinkFPV-cli-maj.cgi` — video mode, CPU overclock + temp throttle, serial,
  flip / Overshoot Fix / HQ i-frames. Plus the shared dashboard + menu link.
- `S40network`, `rc.local` — apply the retry limits at boot and pin the CPU
  governor.

```sh
./vtx-apply-webui-extras.sh trust
./vtx-apply-webui-extras.sh apply
./vtx-apply-webui-extras.sh status
```

Both `apply` scripts ship the **same** `aalinkFPV.cgi`; it shows the channel
group only when `aalinkFPV-channel.cgi` is present and the tuning group only when
`aalinkFPV-conf.cgi` is present — so 1a alone, 1b alone, or both compose into the
right dashboard in any order.

## 2. OSD ground mode — `vtx-osd-mode.sh`

Switches the OSD wiring between **ground** and **stock**:

- **ground** — installs the forward-capable **`vtx-msposd/msposd_patched`** binary
  (the stock APFPV image ships **msposd2**, which *silently ignores* `-o`, so
  without this ground mode looks configured but forwards nothing), points msposd
  at the ground station over UDP (`-d -o <gs>:14550`; `-d` is required so the FC
  is polled and the arm bit exists), sets **`EXTERNAL_OSD=1`** so aalink exports
  its stats, and moves the glyph/TTF fonts aside so nothing is burned into the
  video. The VTX sends **clean** video; the ground station renders the OSD, voice
  alerts, and a genuinely raw recording.
- **stock** — restores the stock msposd binary + init and the fonts (VTX burns
  the OSD into the video again). It prefers the on-board backup made at ground
  time (the exact original), and falls back to the shipped
  **`vtx-msposd/msposd_stock`** (the stock msposd2) if that backup is missing.

Everything ground mode changes — the patched msposd binary (`/usr/bin/msposd`),
the init (`/etc/init.d/S99msposd`), `EXTERNAL_OSD` (`/etc/aalink.conf`) and the
moved fonts — lives on the JFFS2 overlay, so it **persists across reboots**. The
patched binary is uploaded automatically by `ground` (over SCP), so it's a
built-in requirement, not a manual step.

```sh
./vtx-osd-mode.sh ground     # clean video + MSP forwarding to the ground station
./vtx-osd-mode.sh stock      # revert to VTX-rendered OSD
./vtx-osd-mode.sh status
```

`GS_IP` (default `192.168.0.10`) is the ground station — the host MSP is sent to;
override with `GS_IP=...`.

**What `stock` restores.** Running `stock` reverts exactly what `ground` changed
and nothing more: the stock msposd **binary**, its init **options**
(`S99msposd.orig`, verbatim), and the aalink OSD setting (`EXTERNAL_OSD=0`). It
deliberately does **not** touch your link tuning (`THROUGHPUT_PCT`, `MAX_MCS_*`,
`MCS_SOURCE`, channel, bandwidth) — those are separate web-UI choices, so a
`ground`↔`stock` toggle never changes link behaviour behind your back.

## 3. aalink over UDP — `vtx-aalink-udp/`

aalink writes its live stats only to `/tmp/aalink_ext.msg`. On the dongle path
the VTX's TCP uplink is dead, so the ground station can't *fetch* it — but it can
receive it if the VTX *pushes* it (same as MSP). The VTX shell has no UDP-send
tool, so `aalink_udp` (a ~1-file static-ARM binary) reads the file and `sendto`s
it over **UDP 14551** to the ground station. Needs ground mode (`EXTERNAL_OSD=1`)
active so the stats file exists.

```sh
cd vtx-aalink-udp
./deploy-aalink-udp.sh 192.168.0.10        # push, launch, persist in rc.local
```

`aalink_udp` is prebuilt (static armv7l). To rebuild:

```sh
arm-linux-gnueabihf-gcc -static -O2 -o aalink_udp aalink_udp.c
arm-linux-gnueabihf-strip aalink_udp
```

## Ports

| Data | Direction | Port |
|------|-----------|------|
| MSP telemetry (arm, Betaflight OSD) | VTX → GS | UDP **14550** |
| aalink stats (LQ/MCS/bitrate/ch/txpwr) | VTX → GS | UDP **14551** |
| Video (RTP) | VTX → GS | UDP 5600 |

On the ground: run PixelPilot (dongle/APFPV mode) or the PC ground station; both
listen on 14550 (MSP) and 14551 (aalink).
