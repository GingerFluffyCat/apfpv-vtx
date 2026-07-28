#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# flash-restore.sh — flash the greg 10.2 image (and/or the APFPV overlay) back
# onto the VTX over SSH, using flashcp. Restores a working ssc338q/imx415 unit.
#
#   base   : kernel (mtd2) + rootfs (mtd3) from the .tgz — a clean greg 10.2
#   config : ONLY the overlay (mtd4) — restores /etc + /usr config, undoes a bad
#            /etc change without touching the OS
#   full   : base + config (exact snapshot)
#
# SAFETY: does nothing destructive unless CONFIRM=yes is set. Flashing the wrong
# image bricks the board — these images are for THIS SoC/sensor (ssc338q/imx415)
# ONLY. Run the release's md5s first.
#
# Requires the release assets in THIS folder (download from the Releases page):
#   ssc338q_fpv_wyvern-8822cu-nor_greg-10.2.tgz     (for base/full)
#   overlay-apfpv-config-*.bin                       (for config/full)
#
# Usage:  CONFIRM=yes ./flash-restore.sh base|config|full  [vtx-host]
# ---------------------------------------------------------------------------
set -uo pipefail

MODE="${1:-}"
VTX="${2:-${VTX:-192.168.0.1}}"
PASS="${VTX_PASS:-12345}"
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PSCP="${PSCP:-/c/Program Files/PuTTY/pscp.exe}"
HERE="$(cd "$(dirname "$0")" && pwd)"

case "$MODE" in base|config|full) ;; *) echo "usage: CONFIRM=yes $0 base|config|full [vtx-host]" >&2; exit 2 ;; esac

# host-key discovery (regenerates each flash)
HOSTKEY="${HOSTKEY:-}"
[ -z "$HOSTKEY" ] && HOSTKEY=$("$PLINK" -ssh -batch -pw "$PASS" "root@$VTX" exit 2>&1 | grep -oE 'SHA256:[A-Za-z0-9+/=]+' | head -1)
hk() { [ -n "$HOSTKEY" ] && printf -- '-hostkey %s' "$HOSTKEY"; }
sh_vtx() { "$PLINK" -ssh -batch $(hk) -pw "$PASS" "root@$VTX" "$1"; }
cp_vtx() { "$PSCP" -scp -batch $(hk) -pw "$PASS" "$1" "root@$VTX:$2"; }

TGZ=$(ls "$HERE"/ssc338q_fpv_wyvern-8822cu-nor_greg-10.2.tgz 2>/dev/null | head -1)
OVL=$(ls "$HERE"/overlay-apfpv-config-*.bin 2>/dev/null | head -1)

# --- preflight: unpack the tgz locally, confirm the target board matches ---
WORK=""
if [ "$MODE" = base ] || [ "$MODE" = full ]; then
  [ -n "$TGZ" ] || { echo "missing $HERE/ssc338q_fpv_wyvern-8822cu-nor_greg-10.2.tgz" >&2; exit 1; }
  WORK=$(mktemp -d); tar xzf "$TGZ" -C "$WORK" || exit 1
fi
if [ "$MODE" = config ] || [ "$MODE" = full ]; then
  [ -n "$OVL" ] || { echo "missing $HERE/overlay-apfpv-config-*.bin" >&2; exit 1; }
fi

soc=$(sh_vtx "fw_printenv soc 2>/dev/null | cut -d= -f2")
echo "target VTX $VTX reports soc=$soc (this image is for ssc338q)"
[ "$soc" = "ssc338q" ] || { echo "REFUSING: target SoC '$soc' != ssc338q — wrong board." >&2; exit 1; }

if [ "${CONFIRM:-}" != "yes" ]; then
  echo ""
  echo "DRY RUN (set CONFIRM=yes to actually flash). Would flash on $VTX:"
  [ "$MODE" != config ] && echo "  mtd2 (kernel) <- uImage.ssc338q ; mtd3 (rootfs) <- rootfs.squashfs.ssc338q"
  [ "$MODE" != base   ] && echo "  mtd4 (overlay/config) <- $(basename "$OVL")"
  echo "Then: reboot."
  exit 0
fi

# --- flash ---
if [ "$MODE" = base ] || [ "$MODE" = full ]; then
  echo "== flashing base (kernel + rootfs) =="
  cp_vtx "$WORK/uImage.ssc338q"          /tmp/uImage.ssc338q          || exit 1
  cp_vtx "$WORK/rootfs.squashfs.ssc338q" /tmp/rootfs.squashfs.ssc338q || exit 1
  sh_vtx "flashcp -v /tmp/uImage.ssc338q /dev/mtd2 && flashcp -v /tmp/rootfs.squashfs.ssc338q /dev/mtd3 && rm -f /tmp/uImage.ssc338q /tmp/rootfs.squashfs.ssc338q"
fi
if [ "$MODE" = config ] || [ "$MODE" = full ]; then
  echo "== flashing overlay (mtd4 = /etc + /usr config) =="
  cp_vtx "$OVL" /tmp/overlay.bin || exit 1
  sh_vtx "flashcp -v /tmp/overlay.bin /dev/mtd4 && rm -f /tmp/overlay.bin"
fi
echo "== done — rebooting VTX =="
sh_vtx "reboot" 2>/dev/null || true
[ -n "$WORK" ] && rm -rf "$WORK"
echo "Reboot issued. The board will drop off the network for ~30s."
