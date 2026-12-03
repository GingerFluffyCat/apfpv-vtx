# apfpv-vtx

VTX-side scripts for the **APFPV** ground-station setup — the air-unit half of
[PixelPilot](https://github.com/GingerFluffyCat/PixelPilot) (Android) and the
[PC ground station](https://github.com/GingerFluffyCat/apfpv-pc-groundstation).

Six **independent** tools — run only the ones you want:

| Tool | What it does | Run it if… |
|------|--------------|-----------|
| `vtx-apply-wlan-channel.sh` | Wi-Fi **band/channel** fix (core `adapter`) + the channel UI | you want 20 MHz on ch36 or 40 MHz on ch36–40 to work |
| `vtx-apply-webui-extras.sh` | Extra **web UI** tuning (LQ consideration, retry sliders, MCS caps, throughput, video, CPU-OC, serial…) | you want the tuning dashboard |
| `vtx-osd-mode.sh` | Switch OSD to **ground mode** (clean video + MSP forwarding) | you want ground-drawn OSD, raw recording, voice alerts |
| `vtx-aalink-udp/` | Push aalink stats to the ground station over UDP | you want the aalink status line on the ground |
| `vtx-single-antenna.sh` | Run an 8822CU/8812CU VTX on **one antenna port** (1T1R + SINGLE_ANT aalink) | one antenna connector is broken, or you fly a single antenna |
| `vtx-tuning.sh` | Measured **power table**, **24 h DHCP lease**, **1472x816 @120 fps** | you want the bench-validated EMAX Alpha 100 mW tuning |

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
  It also fixes the single-address DHCP handoff (pool = `192.168.0.10` only):
  - the lease file is emptied **after** the old `udhcpd` exits. With
    `remaining yes` udhcpd rewrites its leases on SIGTERM, so emptying it first
    made the new server reload the previous station's lease. Hidden by greg's
    20 s lease; with a long lease the next station got
    `no free IP addresses. OFFER abandoned` (the dongle fell back to its static
    IP after 8 s; phone-Wi-Fi mode got no IP at all). Measured on the phone:
    8 s DHCP failure -> lease in 2.4 s.
  - the DHCP server is reset on **disconnect**, and on connect only when a
    *different* station is still remembered — no more killing udhcpd in the
    middle of the new client's DISCOVER/OFFER.
  - `ap_max_inactivity` 3600 -> 60 s. With `max_num_sta=1` a ground station
    that vanished without a disassoc (app force-closed, dongle unplugged) held
    the only slot for up to an hour; a live ground station sends LQ several
    times a second, so 60 s never evicts it (`disassoc_low_ack` stays 0).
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

## 4. Single-antenna mode — `vtx-single-antenna.sh`

For an **RTL8812CU/8822CU** VTX (the `88x2cu` driver, e.g. the EMAX Wyvern Link
Alpha) with **one working antenna port** — a broken U.FL connector, or a single
antenna by choice. The chip is 2T2R; leaving it in 2T2R with one port empty
transmits into nothing (and risks that port's PA). `apply` makes three changes
and reboots (the driver option only takes effect on a driver reload):

1. **Driver 1T1R on the good path** — `rtw_trx_path_bmp=0x22` (path B, the value
   Realtek's own driver uses for a one-antenna 8822C) or `0x11` (path A, untested)
   on the `88x2cu` insmod line of `/usr/bin/adapter`.
2. **No `[TX-STBC]`** on the 88x2cu `ht_capab` — it needs two TX paths; with it,
   hostapd refuses to start (`Driver does not support configured HT capability
   [TX-STBC]`) and there is no AP at all.
3. **SINGLE_ANT aalink** (`vtx-aalink/aalink`, source `vtx-aalink/aalink.c`) with
   `SINGLE_ANT=1` in `/etc/aalink.conf`. The 2SS aalink pins HT **MCS8-15**
   (two-stream) rates in `rate_ctl`; a 1T radio cannot send them, so ~8 s after a
   station joins all TX stalls and the AP goes silent. With `SINGLE_ANT=1` aalink
   uses MCS0-7, takes the live chain's RSSI instead of averaging in the dead one
   (which halved the uplink LQ), and stops reporting `antenna_mismatch` (no false
   "Check VTX antennas!" on the ground OSD). `SINGLE_ANT` defaults to 0, so the
   binary behaves exactly like the 2SS build on a two-antenna VTX.

```sh
./vtx-single-antenna.sh apply B   # or A; default B. Reboots.
./vtx-single-antenna.sh status    # driver path, SINGLE_ANT, per-chain RSSI
./vtx-single-antenna.sh revert    # ONLY with antennas on both ports. Reboots.
```

`vtx-aalink/aalink` is prebuilt (armv7 hard-float, dynamically linked like the
stock one). To rebuild:

```sh
arm-linux-gnueabihf-gcc -O2 -march=armv7-a -mfpu=neon -mfloat-abi=hard \
  -o aalink vtx-aalink/aalink.c -lpthread -lm
```

**Which port is live?** With the VTX in 2T2R, connect a station and watch
`/proc/net/rtl88x2cu/wlan0/rssi_a` / `rssi_b` while gripping each antenna — the
chain that drops sharply is the live one. Also check the U.FL is fully seated:
on the bench a loose plug cost ~16-25 dB.

**Antenna.** One antenna on one port is only better than two when the two are
poor or loose. Measured here: two loose stock linear antennas -32 dBm vs one
firmly seated Foxeer Lollipop (LHCP) -16 dBm. Match the handedness of the VRX
antennas (the EMAX VRX kit is LHCP); opposite handedness costs ~20 dB.

## 5. Measured tuning — `vtx-tuning.sh`

Bench-validated on an EMAX Wyvern Link Alpha **100 mW** (SSC338Q + IMX415 +
RTL8812CU), single-antenna, as the most stable link so far:

| Change | Why |
|--------|-----|
| `/etc/udhcpd.conf` `opt lease 20` -> `86400` | 20 s lease = renewal every 10 s; one lost renewal and Android drops the Wi-Fi network. The pool is one address that `adapter` pins anyway. |
| `PWR_CU` = `29,29,29,29,29,29,27,24,21` dBm (MCS -4..4) + stock MCS5-7 | The 100 mW PA clips at power index 127: MCS4 @ 29 dBm = **100 % loss** (beacons still arrive, so clients look connected with no video), @ 26 marginal, @ 23 clean; MCS3 @ 29 = 60 % loss, @ 26 clean; MCS0-2 clean @ 29. Table sits ~2 dB under each limit. **29 dBm exceeds the EU 5 GHz limit (200 mW EIRP)** — your call. |
| `video0.qpDelta` removed (majestic default `-4`) | greg ships `-12`, which makes every IDR visibly blocky; the ground now requests an IDR after every dropout, so this matters more. |
| video `1472x816 @ 120` + `isp.exposure: 8` | The IMX415's native 120 fps mode, no scaling, encoder ~84 %. 1080p90 runs the encoder at ~110 % with frame drops; an 11 ms exposure caps 120 fps at ~90 (a 120 fps frame lasts 8.33 ms). 1080p120 isn't possible (falls back to 1472x816). |

```sh
./vtx-tuning.sh apply    # backs up once (*.pre-tuning), restarts aalink + majestic
./vtx-tuning.sh status
./vtx-tuning.sh revert
```

Note: majestic can silently fail to start right after a stop (single-instance
state lingers); the script waits and retries. If you restart it by hand, check
`pidof majestic` and start it again if empty.

### Supervised air_man and msposd (`vtx-tuning/`)

The PixelPilot app (v0.4.14+) changes channel/width and camera mode through
greg's `air_man_ap` (TCP 12355). Two stock init scripts break that:

| Script | Stock problem | Fix |
|--------|---------------|-----|
| `S992air_man` | air_man_ap is started once, unsupervised. A channel switch drops the client before air_man writes its reply, the write raises SIGPIPE, and air_man dies: every later channel/camera change fails until a reboot. | SIGPIPE ignored (the write just returns EPIPE) + a loop that restarts it if it exits. |
| `S99msposd` | air_man's `set_video_mode` sends msposd a SIGHUP, but msposd has no HUP handler and exits: the OSD disappears after every camera-mode change. | A loop that restarts msposd whenever it exits, re-reading the video size each time; `stop` ends the loop. |

```sh
scp vtx-tuning/S992air_man vtx-tuning/S99msposd root@192.168.0.1:/tmp/
ssh root@192.168.0.1 'cp /etc/init.d/S992air_man /etc/init.d/S992air_man.orig;
  cp /etc/init.d/S99msposd /etc/init.d/S99msposd.pre-supervise;
  for f in S992air_man S99msposd; do tr -d "\r" < /tmp/$f > /etc/init.d/$f; chmod 755 /etc/init.d/$f; done;
  killall -q air_man_ap msposd; /etc/init.d/S992air_man start; /etc/init.d/S99msposd start'
```

The web UI scripts in `vtx-wlan-webui/cgi-bin/` also gained the endpoints the
app's "VTX settings" dialog uses: `aalinkFPV-conf.cgi?module=hyst` (aalink `H`,
0-50) and `aalinkFPV-cli-maj.cgi?action=get_gop|set_gop` (`video0.gopSize`,
1/2/3/5/10 s).

## Ports

| Data | Direction | Port |
|------|-----------|------|
| MSP telemetry (arm, Betaflight OSD) | VTX → GS | UDP **14550** |
| aalink stats (LQ/MCS/bitrate/ch/txpwr) | VTX → GS | UDP **14551** |
| Video (RTP) | VTX → GS | UDP 5600 |

On the ground: run PixelPilot (dongle/APFPV mode) or the PC ground station; both
listen on 14550 (MSP) and 14551 (aalink).
