#!/bin/sh
# ---------------------------------------------------------------------------
# tuning-onboard.sh — runs ON THE VTX (busybox ash). Normally pushed and invoked by
# ../vtx-tuning.sh, but can be run by hand:
#   sh tuning-onboard.sh apply | revert | status
#
# The measured tuning for an EMAX Wyvern Link (Alpha) 100 mW VTX (SSC338Q +
# IMX415 + RTL8812CU), bench-validated 2026-12-03 as the most stable link so far:
#
#  1. DHCP lease 20 s -> 86400 s (/etc/udhcpd.conf). With a 20 s lease the phone
#     renews every 10 s; one lost renewal and Android drops the network. The pool
#     is a single address (.10) that the adapter script pins anyway.
#  2. aalink power table PWR_CU (MCS -4..7, 1/100 dBm). Measured with 1400-byte
#     frames at ~1 m: the 100 mW PA clips at power index 127 — MCS4 @29 dBm = 100 %
#     loss (beacons still fine, so clients look "connected" with no video),
#     MCS4 @26 marginal, @23 clean; MCS3 @29 = 60 % loss, @26 clean; MCS0-2 clean
#     @29. Table = ~2 dB under each limit: MCS -4..1 = 29, MCS2 = 27, MCS3 = 24,
#     MCS4 = 21 dBm, then the stock (untested, 20 MHz-only) MCS5-7 values. NOTE: 29 dBm is above the EU 5 GHz limit
#     (200 mW EIRP); it is the user's own choice for this airframe.
#  3. Video 1472x816 @120 fps (the IMX415's native 120 fps mode, no scaling,
#     encoder ~84 %) with isp.exposure 8 ms. 1080p90 runs the encoder at ~110 %
#     (frame drops); 11 ms exposure caps 120 fps at ~90 (a 120 fps frame is 8.33 ms).
#     1080p120 is not possible (majestic falls back to 1472x816); 3000x1688@60 and
#     1080p60 via the 3K mode run hotter/slower.
# Backups (made once): <file>.pre-tuning for udhcpd.conf, aalink.conf, majestic.yaml
# ---------------------------------------------------------------------------
PWR='2900,2900,2900,2900,2900,2900,2700,2400,2100,1450,1400,1300'

restart_majestic() {
  # majestic keeps single-instance state briefly after exit: a start right after a
  # stop can silently not start. Stop, wait for the pid to go, then start until up.
  /etc/init.d/S95majestic stop >/dev/null 2>&1
  i=0; while pidof majestic >/dev/null && [ $i -lt 20 ]; do sleep 1; i=$((i+1)); done
  sleep 3
  for t in 1 2 3; do
    /etc/init.d/S95majestic start >/dev/null 2>&1; sleep 8
    pidof majestic >/dev/null && return 0
    sleep 3
  done
  echo "WARNING: majestic did not start - run /etc/init.d/S95majestic start" >&2
}

case "${1:-status}" in
apply)
  for f in /etc/udhcpd.conf /etc/aalink.conf /etc/majestic.yaml; do
    [ -f "$f.pre-tuning" ] || cp "$f" "$f.pre-tuning"
  done
  sed -i 's/^opt lease .*/opt lease 86400/' /etc/udhcpd.conf
  sed -i "s/^PWR_CU=.*/PWR_CU=$PWR/" /etc/aalink.conf
  # video0.qpDelta is DROPPED so majestic's default (-4) applies: the -12 greg ships makes every
  # IDR visibly blocky, and the ground now asks for an IDR after every dropout.
  awk 'BEGIN{v=0;i=0} /^[a-z]/{v=($0 ~ /^video0:/); i=($0 ~ /^isp:/)}
       v && /^  qpDelta:/{next}
       v && /^  size:/{sub(/size: *[0-9x]+/,"size: 1472x816")}
       v && /^  fps:/{sub(/fps: *[0-9]+/,"fps: 120")}
       i && /^  exposure:/{sub(/exposure: *[0-9]+/,"exposure: 8")} {print}' \
      /etc/majestic.yaml > /tmp/mj.yaml && cp /tmp/mj.yaml /etc/majestic.yaml
  sync
  /etc/init.d/S991aalink stop >/dev/null 2>&1; /etc/init.d/S991aalink start >/dev/null 2>&1
  restart_majestic
  sh "$0" status
  ;;
revert)
  for f in /etc/udhcpd.conf /etc/aalink.conf /etc/majestic.yaml; do
    [ -f "$f.pre-tuning" ] && cp "$f.pre-tuning" "$f" && echo "restored $f"
  done
  sync
  /etc/init.d/S991aalink stop >/dev/null 2>&1; /etc/init.d/S991aalink start >/dev/null 2>&1
  restart_majestic
  ;;
status)
  echo "lease: $(grep '^opt lease' /etc/udhcpd.conf)"
  echo "$(grep '^PWR_CU=' /etc/aalink.conf)"
  echo "video0: $(grep -A12 '^video0:' /etc/majestic.yaml | grep -E 'size|fps|qpDelta' | tr -s ' \n' ' ')| isp $(grep -A3 '^isp:' /etc/majestic.yaml | grep exposure | tr -s ' ') (no qpDelta = default -4)"
  F=/proc/mi_modules/mi_venc/mi_venc0
  [ -r $F ] && echo "encoder: $(awk '/UtilHw/{getline; print $NF"%"}' $F) load, $(awk '/Fps_1s/{getline; print $9}' $F) fps out"
  echo "aalink now: $(grep -E '^(mcs|txpwr_dbm)=' /tmp/aalink_ext.msg 2>/dev/null | tr '\n' ' ')"
  ;;
*) echo "usage: $0 apply | revert | status" >&2; exit 2 ;;
esac
