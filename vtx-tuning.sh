#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# vtx-tuning.sh — the measured link/video tuning for the EMAX Wyvern Link (Alpha)
# 100 mW VTX (SSC338Q + IMX415 + RTL8812CU). Independent of the other scripts.
#
#   - DHCP lease 20 s -> 24 h (a lost renewal made Android drop the network)
#   - aalink PWR_CU table capped where the 100 mW PA stops clipping
#     (MCS<=1 29, MCS2 27, MCS3 24, MCS4 21 dBm) — 29 dBm is above the EU limit
#   - video 1472x816 @120 fps + exposure 8 ms (sensor-native 120 fps mode)
# Details and measurements: vtx-tuning/tuning-onboard.sh.
#
#   ./vtx-tuning.sh trust
#   ./vtx-tuning.sh apply     # backs up once (*.pre-tuning), restarts aalink + majestic
#   ./vtx-tuning.sh revert    # restore the backups
#   ./vtx-tuning.sh status
#
# VTX address: VTX= env (default 192.168.0.1). Login root / 12345 (VTX_PASS=).
# ---------------------------------------------------------------------------
set -uo pipefail

VTX="${VTX:-192.168.0.1}"
PASS="${VTX_PASS:-12345}"
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PSCP="${PSCP:-/c/Program Files/PuTTY/pscp.exe}"
HERE="$(cd "$(dirname "$0")" && pwd)"

HOSTKEY="${HOSTKEY:-}"
discover_hostkey() {
  [ -n "$HOSTKEY" ] && return 0
  HOSTKEY=$("$PLINK" -ssh -batch -pw "$PASS" "root@$VTX" exit 2>&1 | grep -oE 'SHA256:[A-Za-z0-9+/=]+' | head -1)
  [ -n "$HOSTKEY" ] && echo "(host key discovered: $HOSTKEY)" || echo "(host key already trusted or board unreachable)"
}
hk() { [ -n "$HOSTKEY" ] && printf -- '-hostkey %s' "$HOSTKEY"; }
sh_vtx() { "$PLINK" -ssh -batch $(hk) -pw "$PASS" "root@$VTX" "$1"; }
cp_vtx() { "$PSCP" -scp -batch $(hk) -pw "$PASS" "$1" "root@$VTX:$2"; }   # -scp: VTX has no sftp

case "${1:-status}" in
trust)
  echo y | "$PLINK" -ssh -pw "$PASS" "root@$VTX" "echo host key accepted" 2>&1 | tail -1
  ;;
apply|revert|status)
  discover_hostkey
  cp_vtx "$HERE/vtx-tuning/tuning-onboard.sh" /tmp/tuning-onboard.sh || exit 1
  sh_vtx "sh /tmp/tuning-onboard.sh $1"
  ;;
*)
  echo "usage: $0 trust|apply|revert|status" >&2; exit 2 ;;
esac
