# Known-good VTX config — 2026-12-03

Exact files pulled from the live VTX after `vtx-single-antenna.sh apply B` +
`vtx-tuning.sh apply`, the most stable link tested so far. Reference only — use
the scripts to apply, these are for diffing after a reflash or a regression.

**Hardware:** EMAX Wyvern Link (Alpha) 100 mW — SSC338Q, IMX415, RTL8812CU
(USB `0bda:c812`, `88x2cu`), greg APFPV 10.2 base. Port A connector broken;
one Foxeer Lollipop **LHCP** on port B. Ground: EMAX Alpha VRX (RTL8812AU,
LHCP omni + patch) on the phone via PixelPilot (devourer APFPV station).

| File | On the VTX |
|------|-----------|
| `adapter` | `/usr/bin/adapter` — `rtw_trx_path_bmp=0x22`, no `[TX-STBC]` on the 88x2cu line |
| `aalink.conf` | `/etc/aalink.conf` — `SINGLE_ANT=1`, measured `PWR_CU` |
| `udhcpd.conf` | `/etc/udhcpd.conf` — `opt lease 86400` |
| `majestic.yaml` | `/etc/majestic.yaml` — video0 1472x816 @120, isp exposure 8 |

`/usr/bin/aalink` = `vtx-aalink/aalink` (md5 `33168a1e1f1e8708636c0616e9054bfa`).

Live readings at capture: 1T1R path B, ch36 / 40 MHz, aalink MCS4 @ 21 dBm,
encoder 84 % at ~118-120 fps.
