#!/bin/sh
# ---------------------------------------------------------------------------
# single-antenna-onboard.sh — runs ON THE VTX (busybox ash). Normally pushed and
# invoked by ../vtx-single-antenna.sh, but can be run by hand:
#   sh single-antenna-onboard.sh apply [B|A]   # default B
#   sh single-antenna-onboard.sh revert
#   sh single-antenna-onboard.sh status
#
# For an RTL8812CU/8822CU (88x2cu) VTX with ONE working antenna port (the other
# connector broken / no antenna fitted). It:
#   1. loads the driver 1T1R on the good path (rtw_trx_path_bmp: 0x22 = path B,
#      0x11 = path A) so nothing transmits into the empty port;
#   2. drops [TX-STBC] from the 88x2cu ht_capab — hostapd refuses it with one TX
#      path ("Driver does not support configured HT capability [TX-STBC]") and the
#      AP never starts;
#   3. installs the SINGLE_ANT-capable aalink (expected at /tmp/aalink.new) and sets
#      SINGLE_ANT=1: aalink then uses HT 1SS rates (MCS0-7). The stock/2SS aalink
#      writes HT MCS8-15 to rate_ctl, which a 1T radio cannot send -> all TX stalls
#      ~8 s after a station joins and the AP goes silent. SINGLE_ANT also reads the
#      live chain instead of averaging in the dead one, and stops reporting
#      antenna_mismatch (no false "Check VTX antennas!" on the ground OSD).
# The driver parameter only takes effect on a driver reload, so apply/revert reboot.
# Backups (made once): /usr/bin/adapter.pre-1ant, /usr/bin/aalink.pre-1ant,
#                      /etc/aalink.conf.pre-1ant
# ---------------------------------------------------------------------------
ADAPTER=/usr/bin/adapter
CONF=/etc/aalink.conf

set_single_ant() {
  if grep -q '^SINGLE_ANT=' "$CONF"; then sed -i "s/^SINGLE_ANT=.*/SINGLE_ANT=$1/" "$CONF"
  else echo "SINGLE_ANT=$1" >> "$CONF"; fi
}

case "${1:-status}" in
apply)
  case "${2:-B}" in
    B|b) BMP=0x22 ;;
    A|a) BMP=0x11; echo "NOTE: path A (0x11) has not been bench-tested; path B (0x22) has." ;;
    *) echo "path must be A or B" >&2; exit 2 ;;
  esac
  grep -q 'driver=88x2cu' "$ADAPTER" || { echo "adapter has no 88x2cu branch - not an 8822CU/8812CU VTX?" >&2; exit 1; }
  [ -x /tmp/aalink.new ] || { echo "missing /tmp/aalink.new (the SINGLE_ANT aalink)" >&2; exit 1; }
  [ -f "$ADAPTER.pre-1ant" ] || cp "$ADAPTER" "$ADAPTER.pre-1ant"
  [ -f /usr/bin/aalink.pre-1ant ] || cp /usr/bin/aalink /usr/bin/aalink.pre-1ant
  [ -f "$CONF.pre-1ant" ] || cp "$CONF" "$CONF.pre-1ant"

  # 1. driver path (idempotent: strip any old value, then add)
  sed -i 's/ rtw_trx_path_bmp=0x[0-9a-fA-F]*//g' "$ADAPTER"
  sed -i "s/rtw_ampdu_enable=1 rtw_tx_ampdu_amsdu=1/rtw_ampdu_enable=1 rtw_tx_ampdu_amsdu=1 rtw_trx_path_bmp=$BMP/g" "$ADAPTER"
  # 2. no TX-STBC on the 88x2cu ht_capab line (the line right after driver=88x2cu)
  sed -i '/driver=88x2cu/{n;s/\[TX-STBC\]//}' "$ADAPTER"
  sh -n "$ADAPTER" || { echo "adapter syntax check FAILED - restoring" >&2; cp "$ADAPTER.pre-1ant" "$ADAPTER"; exit 1; }
  # 3. aalink
  /etc/init.d/S991aalink stop >/dev/null 2>&1
  mv /tmp/aalink.new /usr/bin/aalink && chmod 755 /usr/bin/aalink
  set_single_ant 1
  sync
  echo "path_bmp=$BMP lines: $(grep -c "rtw_trx_path_bmp=$BMP" "$ADAPTER")  TX-STBC left on 88x2cu line: $(sed -n '/driver=88x2cu/{n;p}' "$ADAPTER" | grep -c TX-STBC)"
  echo "rebooting so the driver reloads 1T1R..."
  reboot
  ;;
revert)
  for f in "$ADAPTER" /usr/bin/aalink "$CONF"; do
    [ -f "$f.pre-1ant" ] && cp "$f.pre-1ant" "$f" && echo "restored $f"
  done
  [ -f "$CONF.pre-1ant" ] || set_single_ant 0
  sync
  echo "Only revert with an antenna on BOTH ports. Rebooting..."
  reboot
  ;;
status)
  echo "driver rtw_trx_path_bmp: $(cat /sys/module/88x2cu/parameters/rtw_trx_path_bmp 2>/dev/null) (34=0x22 path B, 17=0x11 path A, 0=both)"
  grep -o 'trx_path_bmp:[^,]*' /proc/net/rtl88x2cu/wlan0/hal_trx_mode 2>/dev/null
  echo "aalink: $(grep '^SINGLE_ANT=' "$CONF" || echo 'SINGLE_ANT unset'), $(strings /usr/bin/aalink | grep -c '^SINGLE_ANT$') SINGLE_ANT-capable binary"
  echo "per-chain RSSI: a=$(cat /proc/net/rtl88x2cu/wlan0/rssi_a 2>/dev/null)% b=$(cat /proc/net/rtl88x2cu/wlan0/rssi_b 2>/dev/null)%"
  iw dev wlan0 info 2>/dev/null | grep -E 'type|channel|txpower'
  ;;
*) echo "usage: $0 apply [B|A] | revert | status" >&2; exit 2 ;;
esac
