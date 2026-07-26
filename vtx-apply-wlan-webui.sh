#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# vtx-apply-wlan-webui.sh — re-apply ONLY the wlan fixes and the aalinkFPV web
# UI onto a freshly flashed stock VTX. Deliberately does NOT touch anything
# from the ground-OSD experiment (no msposd forwarding, no EXTERNAL_OSD, no
# font moves) — video keeps working exactly as the fresh image streams it.
#
# The files come from the pre-reflash overlay capture
# (vtx-backup-image/mtd4-rootfs_data.bin, extracted with jefferson), staged in
# vtx-wlan-webui/. What each one is and why it is included:
#
#   adapter          THE wlan fix. Diffed against its own .orig on the board:
#                    - VHT80 center-frequency index derived per channel (36-48
#                      ->42, 149-161->155, ...) — without it hostapd rejects the
#                      config ("Wrong coupling between HT and VHT") and never
#                      starts on 80 MHz.
#                    - HT40 secondary side matched to the channel's legal pair
#                      ([HT40+] for lower-of-pair, [HT40-] for upper) — without
#                      it hostapd logs "HT40 channel pair not allowed" and
#                      silently falls back to 20 MHz.
#                    - [MAX-AMSDU-7935] in ht_capab (the A-MSDU capability the
#                      dongle advertises and de-aggregates).
#   cgi-bin/aalinkFPV*.cgi   The extended web UI: channel + bandwidth page
#                    (-wlan/-channel), full aalink.conf editor with all 5
#                    MCS_SOURCE values and the 1..64 retry sliders (-conf),
#                    video (-video), CPU overclock (-cpu-oc), serial (-serial),
#                    channel troubleshooting (-channel-troubleshoot), majestic
#                    CLI (-cli-maj), and the main page (aalinkFPV.cgi).
#   cgi-bin/p/header.cgi     Adds the aalinkFPV entry to the web UI menu — the
#                    suite is unreachable from the UI without it.
#   S40network       Applies retry_short/retry_long from aalink.conf at boot
#                    (the retry-limit feature the -conf page exposes).
#   rc.local         Pins the CPU governor/frequency (the -cpu-oc companion).
#
#   ./vtx-apply-wlan-webui.sh trust    # accept the post-reflash host key once
#   ./vtx-apply-wlan-webui.sh apply    # push files + set exec bits + restart
#   ./vtx-apply-wlan-webui.sh status   # verify what is live
# ---------------------------------------------------------------------------
set -uo pipefail

VTX="${VTX:-192.168.178.50}"
PASS="${VTX_PASS:-12345}"
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PSCP="${PSCP:-/c/Program Files/PuTTY/pscp.exe}"
# Host key handling: every reflash regenerates the board's dropbear key, so a
# pinned fingerprint dies with each flash. Instead the key is DISCOVERED on
# first contact: plink -batch refuses unknown keys but prints the SHA256 in its
# error, which we parse and then pin for the rest of the run. Override with
# HOSTKEY= to pin one explicitly.
HOSTKEY="${HOSTKEY:-}"
discover_hostkey() {
  [ -n "$HOSTKEY" ] && return 0
  HOSTKEY=$("$PLINK" -ssh -batch -pw "$PASS" "root@$VTX" exit 2>&1             | grep -oE 'SHA256:[A-Za-z0-9+/=]+' | head -1)
  if [ -n "$HOSTKEY" ]; then
    echo "(host key discovered: $HOSTKEY)"
  else
    # No fingerprint in the output usually means the key is already cached by
    # PuTTY -- in that case plain -batch works and we pass no -hostkey at all.
    echo "(host key already trusted or board unreachable)"
  fi
}
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/vtx-wlan-webui"

hk_args() { [ -n "$HOSTKEY" ] && printf -- '-hostkey %s' "$HOSTKEY"; }
sh_vtx() { "$PLINK" -ssh -batch $(hk_args) -pw "$PASS" "root@$VTX" "$1"; }
# -scp: the VTX has no sftp-server; plain SCP protocol only.
cp_vtx() { "$PSCP" -scp -batch $(hk_args) -pw "$PASS" "$1" "root@$VTX:$2"; }

case "${1:-status}" in

trust)
  # The reflash regenerated the dropbear host key, so any pinned fingerprint is
  # stale. This stores the new key in PuTTY's cache; -batch calls then work.
  echo y | "$PLINK" -ssh -pw "$PASS" "root@$VTX" "echo host key accepted" 2>&1 | tail -1
  ;;

apply)
  discover_hostkey
  [ -d "$SRC" ] || { echo "missing $SRC" >&2; exit 1; }
  echo "== 1/4 backing up the stock originals on the VTX (once) =="
  sh_vtx "[ -f /usr/bin/adapter.orig ] || cp /usr/bin/adapter /usr/bin/adapter.orig; [ -f /etc/init.d/S40network.orig ] || cp /etc/init.d/S40network /etc/init.d/S40network.orig; [ -f /var/www/cgi-bin/p/header.cgi.orig ] || cp /var/www/cgi-bin/p/header.cgi /var/www/cgi-bin/p/header.cgi.orig"

  echo "== 2/4 pushing files =="
  for f in "$SRC"/cgi-bin/aalinkFPV*.cgi; do
    cp_vtx "$f" /var/www/cgi-bin/ || exit 1
  done
  cp_vtx "$SRC/cgi-bin/p/header.cgi" /var/www/cgi-bin/p/ || exit 1
  cp_vtx "$SRC/adapter"    /usr/bin/adapter        || exit 1
  cp_vtx "$SRC/S40network" /etc/init.d/S40network  || exit 1
  cp_vtx "$SRC/rc.local"   /etc/rc.local           || exit 1

  echo "== 3/4 exec bits =="
  sh_vtx "chmod +x /var/www/cgi-bin/aalinkFPV*.cgi /var/www/cgi-bin/p/header.cgi /usr/bin/adapter /etc/init.d/S40network /etc/rc.local"

  echo "== 4/4 restart networking so the adapter fix takes effect =="
  # adapter is invoked by hostapd_cli on events and by S40network at ifup; a
  # network restart re-runs the whole chain with the fixed channel/center logic.
  sh_vtx "/etc/init.d/S40network restart >/dev/null 2>&1; sleep 6; iw dev wlan0 info 2>/dev/null | grep -E 'ssid|channel|type'"
  echo "Done. Open http://$VTX/cgi-bin/aalinkFPV.cgi to confirm the web UI."
  ;;

status)
  discover_hostkey
  sh_vtx "echo '--- aalinkFPV suite ---'; ls /var/www/cgi-bin/aalinkFPV*.cgi 2>/dev/null | wc -l; echo '--- adapter has the VHT80 fix? ---'; grep -c 'center=42' /usr/bin/adapter 2>/dev/null; echo '--- menu links suite? ---'; grep -c aalinkFPV /var/www/cgi-bin/p/header.cgi 2>/dev/null; echo '--- wlan0 ---'; iw dev wlan0 info 2>/dev/null | grep -E 'ssid|channel|type'; echo '--- ground-OSD absent (want: no -d -o) ---'; ps w | grep '[m]sposd' | grep -v 'sh -c' | head -1"
  ;;

*)
  echo "usage: $0 trust|apply|status" >&2; exit 2 ;;
esac
