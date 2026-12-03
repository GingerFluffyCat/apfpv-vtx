#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# vtx-single-antenna.sh — run an 8822CU/8812CU VTX on ONE antenna port.
#
# Use when one antenna connector is broken or only one antenna is fitted. Loads the
# driver 1T1R on the good path, removes [TX-STBC] (needs 2 TX paths; hostapd won't
# start with it), and installs the SINGLE_ANT aalink (vtx-aalink/aalink) with
# SINGLE_ANT=1 so it uses 1-stream rates. Details: vtx-1ant/single-antenna-onboard.sh.
#
#   ./vtx-single-antenna.sh trust          # accept the (post-reflash) host key once
#   ./vtx-single-antenna.sh apply [B|A]    # default path B (bench-tested); reboots
#   ./vtx-single-antenna.sh revert         # back to 2 antennas; reboots
#   ./vtx-single-antenna.sh status
#
# Find the live port first: with both antennas on, grip each one while watching
# /proc/net/rtl88x2cu/wlan0/rssi_a and rssi_b — the one that drops is in use.
# Never revert (2T2R) without an antenna on BOTH ports: TX into an empty port.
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

push_onboard() { cp_vtx "$HERE/vtx-1ant/single-antenna-onboard.sh" /tmp/single-antenna-onboard.sh || exit 1; }

case "${1:-status}" in
trust)
  echo y | "$PLINK" -ssh -pw "$PASS" "root@$VTX" "echo host key accepted" 2>&1 | tail -1
  ;;
apply)
  discover_hostkey
  push_onboard
  cp_vtx "$HERE/vtx-aalink/aalink" /tmp/aalink.new || exit 1
  sh_vtx "chmod 755 /tmp/aalink.new; sh /tmp/single-antenna-onboard.sh apply ${2:-B}"
  echo "The VTX is rebooting (~1-2 min until the AP is back). Then: $0 status"
  ;;
revert)
  discover_hostkey
  push_onboard
  sh_vtx "sh /tmp/single-antenna-onboard.sh revert"
  ;;
status)
  discover_hostkey
  push_onboard
  sh_vtx "sh /tmp/single-antenna-onboard.sh status"
  ;;
*)
  echo "usage: $0 trust|apply [B|A]|revert|status" >&2; exit 2 ;;
esac
