#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# vtx-apply-webui-extras.sh — SCRIPT 2 of 2.
#
# Applies the EXTRA web UI features that are NOT the Wi-Fi band/channel change:
# the LQ Consideration (MCS source) control, the two retry-limit sliders, MCS
# caps, link-resilience / throughput, video mode, OSD scale, flip / Overshoot
# Fix / focus mode, temperature throttle, CPU overclock, and serial. It does NOT
# touch Wi-Fi bands or channels, so it's region-agnostic.
#
# Composes with vtx-apply-wlan-channel.sh (SCRIPT 1): the dashboard page ships
# identically in both and feature-detects which backend cgi are installed, so
#   this script only  -> extras-only dashboard
#   channel only      -> channel-only dashboard
#   both              -> full dashboard   (order-independent)
#
# Pushes:
#   aalinkFPV.cgi                    -> /var/www/cgi-bin/   (shared dashboard)
#   aalinkFPV-conf.cgi               -> retry limits, MCS source (LQ), MCS caps,
#                                       throughput, link resilience, focus mode
#   aalinkFPV-video.cgi              -> video mode
#   aalinkFPV-cpu-oc.cgi             -> CPU overclock + temperature throttle
#   aalinkFPV-serial.cgi             -> flight-controller serial
#   aalinkFPV-cli-maj.cgi            -> flip / Overshoot Fix / HQ i-frames
#   p/header.cgi                     -> web UI menu link
#   S40network                       -> applies retry_short/retry_long at boot
#   rc.local                         -> pins the CPU governor/frequency
#
#   ./vtx-apply-webui-extras.sh trust
#   ./vtx-apply-webui-extras.sh apply
#   ./vtx-apply-webui-extras.sh status
#
# VTX address: VTX= env (default 192.168.178.50). Login root / 12345 (VTX_PASS=).
# ---------------------------------------------------------------------------
set -uo pipefail

VTX="${VTX:-192.168.178.50}"
PASS="${VTX_PASS:-12345}"
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PSCP="${PSCP:-/c/Program Files/PuTTY/pscp.exe}"
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/vtx-wlan-webui"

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

apply)
  discover_hostkey
  [ -d "$SRC" ] || { echo "missing $SRC" >&2; exit 1; }
  echo "== 1/4 backing up stock originals (once) =="
  sh_vtx "[ -f /etc/init.d/S40network.orig ] || cp /etc/init.d/S40network /etc/init.d/S40network.orig; [ -f /var/www/cgi-bin/p/header.cgi.orig ] || cp /var/www/cgi-bin/p/header.cgi /var/www/cgi-bin/p/header.cgi.orig"

  echo "== 2/4 pushing the extra web UI + backends =="
  for f in aalinkFPV.cgi aalinkFPV-conf.cgi aalinkFPV-video.cgi aalinkFPV-cpu-oc.cgi aalinkFPV-serial.cgi aalinkFPV-cli-maj.cgi; do
    cp_vtx "$SRC/cgi-bin/$f" /var/www/cgi-bin/ || exit 1
  done
  cp_vtx "$SRC/cgi-bin/p/header.cgi" /var/www/cgi-bin/p/ || exit 1
  cp_vtx "$SRC/S40network" /etc/init.d/S40network || exit 1
  cp_vtx "$SRC/rc.local"   /etc/rc.local          || exit 1

  echo "== 3/4 exec bits =="
  sh_vtx "chmod +x /var/www/cgi-bin/aalinkFPV*.cgi /var/www/cgi-bin/p/header.cgi /etc/init.d/S40network /etc/rc.local"

  echo "== 4/4 apply boot-time settings =="
  # S40network applies retry_short/retry_long from aalink.conf; rc.local pins the
  # CPU governor. Re-run S40network now so the retry limits take effect without a
  # reboot; the CPU-OC pin from rc.local applies on next boot.
  sh_vtx "/etc/init.d/S40network restart >/dev/null 2>&1; sleep 4; echo 'retry limits + extras applied'"
  echo "Done. Open http://$VTX/cgi-bin/aalinkFPV.cgi -- the extra controls are now shown."
  ;;

status)
  discover_hostkey
  sh_vtx "echo '--- extras UI installed? ---'; ls /var/www/cgi-bin/aalinkFPV-conf.cgi 2>/dev/null && echo yes || echo no; echo '--- retry limits at boot? ---'; grep -c 'retry_short\|retry_long' /etc/init.d/S40network 2>/dev/null; echo '--- CPU gov pinned? ---'; grep -c 'governor\|scaling' /etc/rc.local 2>/dev/null"
  ;;

*)
  echo "usage: $0 trust|apply|status" >&2; exit 2 ;;
esac
