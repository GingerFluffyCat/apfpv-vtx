#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# deploy-aalink-udp.sh — push the aalink_udp relay to the VTX, launch it, and
# make it start on boot.
#
# WHY. aalink writes its live stats only to /tmp/aalink_ext.msg (EXTERNAL_OSD=1).
# On the dongle path the TCP uplink to the VTX is dead, so the ground station
# cannot FETCH that file over HTTP -- but it CAN receive it if the VTX PUSHES it
# (the same reason MSP works). The VTX shell has no UDP-send tool (busybox nc has
# no -u, /dev/udp is unsupported by ash, no socat/ncat), so aalink_udp is a tiny
# static-ARM binary that reads the file and sendto()s it over UDP to the ground
# station. PixelPilot and the PC ground station both listen on UDP 14551.
#
#   GS_IP must be the SAME host msposd forwards MSP to (192.168.0.10 in AP mode),
#   because that is the ground station. aalink uses port 14551, MSP uses 14550.
#
# Usage:  ./deploy-aalink-udp.sh [gs-ip=192.168.0.10] [vtx-host=192.168.178.50]
# ---------------------------------------------------------------------------
set -uo pipefail

GS_IP="${1:-192.168.0.10}"
VTX="${2:-${VTX:-192.168.178.50}}"
PORT="${PORT:-14551}"
PASS="${VTX_PASS:-12345}"
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PSCP="${PSCP:-/c/Program Files/PuTTY/pscp.exe}"
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="$HERE/aalink_udp"

[ -f "$BIN" ] || { echo "missing prebuilt $BIN (build with: arm-linux-gnueabihf-gcc -static -O2 -o aalink_udp aalink_udp.c)" >&2; exit 1; }

# Discover the (post-reflash regenerating) dropbear host key on first contact.
HOSTKEY="${HOSTKEY:-}"
if [ -z "$HOSTKEY" ]; then
  HOSTKEY=$("$PLINK" -ssh -batch -pw "$PASS" "root@$VTX" exit 2>&1 | grep -oE 'SHA256:[A-Za-z0-9+/=]+' | head -1)
fi
hk() { [ -n "$HOSTKEY" ] && printf -- '-hostkey %s' "$HOSTKEY"; }

echo "== pushing aalink_udp to the VTX =="
# -scp: the VTX has no sftp-server; plain SCP protocol only.
"$PSCP" -scp -batch $(hk) -pw "$PASS" "$BIN" "root@$VTX:/usr/bin/aalink_udp" || exit 1

echo "== launching it (-> $GS_IP:$PORT) and persisting across reboots =="
"$PLINK" -ssh -batch $(hk) -pw "$PASS" "root@$VTX" "
  chmod +x /usr/bin/aalink_udp
  killall aalink_udp 2>/dev/null
  # Persist: append a launch line to rc.local (idempotent).
  grep -q aalink_udp /etc/rc.local 2>/dev/null || \
    sed -i 's#^exit 0#/usr/bin/aalink_udp $GS_IP $PORT 500 \&\nexit 0#' /etc/rc.local
  /usr/bin/aalink_udp $GS_IP $PORT 500 >/tmp/aalink_udp.log 2>&1 &
  sleep 1
  echo -n 'running: '; pidof aalink_udp && echo OK || echo 'FAILED (see /tmp/aalink_udp.log)'
  echo -n 'stats file: '; head -c 80 /tmp/aalink_ext.msg 2>/dev/null || echo '(no /tmp/aalink_ext.msg -- is EXTERNAL_OSD=1? run vtx-osd-mode.sh ground)'
"
echo "Done. The ground station (PixelPilot / PC GS) listens on UDP $PORT."
