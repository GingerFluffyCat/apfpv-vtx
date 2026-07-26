#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# vtx-apply-wlan-channel.sh — SCRIPT 1 of 2.
#
# Applies ONLY the Wi-Fi band/channel change: the driver fix (`adapter`) plus the
# channel/bandwidth part of the web UI. This is the **EU** enablement (working
# 20 MHz on ch36, 40 MHz on ch36-40, 5.2 GHz UNII-1). Skip it entirely if you
# don't need the EU channels — the stock image keeps its full channel list.
#
# Composes with vtx-apply-webui-extras.sh (SCRIPT 2): the dashboard page ships
# identically in both and feature-detects which backend cgi are installed, so
#   this script only  -> channel-only dashboard
#   extras only       -> extras-only dashboard
#   both              -> full dashboard   (order-independent)
#
# Pushes:
#   adapter                          -> /usr/bin/adapter        (the band/channel fix)
#   aalinkFPV.cgi                    -> /var/www/cgi-bin/        (shared dashboard)
#   aalinkFPV-channel.cgi            -> channel/bandwidth backend
#   aalinkFPV-channel-troubleshoot.cgi
#   aalinkFPV-wlan.cgi               -> SSID/pass backend
#   p/header.cgi                     -> web UI menu link
#
#   ./vtx-apply-wlan-channel.sh trust    # accept the (post-reflash) host key once
#   ./vtx-apply-wlan-channel.sh apply    # push files + restart networking
#   ./vtx-apply-wlan-channel.sh status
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

# Host key is discovered on first contact (each reflash regenerates it); override
# with HOSTKEY=SHA256:... to pin.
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
  sh_vtx "[ -f /usr/bin/adapter.orig ] || cp /usr/bin/adapter /usr/bin/adapter.orig; [ -f /var/www/cgi-bin/p/header.cgi.orig ] || cp /var/www/cgi-bin/p/header.cgi /var/www/cgi-bin/p/header.cgi.orig"

  echo "== 2/4 pushing the band/channel fix + channel UI =="
  cp_vtx "$SRC/adapter" /usr/bin/adapter || exit 1
  for f in aalinkFPV.cgi aalinkFPV-channel.cgi aalinkFPV-channel-troubleshoot.cgi aalinkFPV-wlan.cgi; do
    cp_vtx "$SRC/cgi-bin/$f" /var/www/cgi-bin/ || exit 1
  done
  cp_vtx "$SRC/cgi-bin/p/header.cgi" /var/www/cgi-bin/p/ || exit 1

  echo "== 3/4 exec bits =="
  sh_vtx "chmod +x /usr/bin/adapter /var/www/cgi-bin/aalinkFPV*.cgi /var/www/cgi-bin/p/header.cgi"

  echo "== 4/4 restart networking so the adapter fix takes effect =="
  sh_vtx "/etc/init.d/S40network restart >/dev/null 2>&1; sleep 6; iw dev wlan0 info 2>/dev/null | grep -E 'ssid|channel|type'"
  echo "Done. Open http://$VTX/cgi-bin/aalinkFPV.cgi -- the channel section is now shown."
  ;;

status)
  discover_hostkey
  sh_vtx "echo '--- channel UI installed? ---'; ls /var/www/cgi-bin/aalinkFPV-channel.cgi 2>/dev/null && echo yes || echo no; echo '--- adapter has the VHT80 fix? (want >=1) ---'; grep -c 'center=42' /usr/bin/adapter 2>/dev/null; echo '--- wlan0 ---'; iw dev wlan0 info 2>/dev/null | grep -E 'ssid|channel|type'"
  ;;

*)
  echo "usage: $0 trust|apply|status" >&2; exit 2 ;;
esac
