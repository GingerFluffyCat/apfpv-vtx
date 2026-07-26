#!/bin/sh
echo "Content-type: application/json"
echo ""

ACTION=$(echo "$QUERY_STRING" | sed -n 's/^.*action=\([^&]*\).*$/\1/p')
SSID_RAW=$(echo "$QUERY_STRING" | sed -n 's/^.*ssid=\([^&]*\).*$/\1/p')
PASS_RAW=$(echo "$QUERY_STRING" | sed -n 's/^.*pass=\([^&]*\).*$/\1/p')

urldecode() {
  str="$1"
  str=${str//+/ }
  printf '%b' "${str//%/\\x}"
}

get_wifi() {
  SSID=$(fw_printenv wlanssid 2>/dev/null | cut -d= -f2-)
  PASS=$(fw_printenv wlanpass 2>/dev/null | cut -d= -f2-)

  printf '{"wlanssid":"%s","wlanpass":"%s"}' "$SSID" "$PASS"
}

set_wifi() {
  SSID=$(urldecode "$SSID_RAW")
  PASS=$(urldecode "$PASS_RAW")

  if [ -z "$SSID" ]; then
    echo '{"error":"Missing SSID"}'
    exit 1
  fi

  if [ -z "$PASS" ]; then
    echo '{"error":"Missing passphrase"}'
    exit 1
  fi

  fw_setenv wlanssid "$SSID"
  fw_setenv wlanpass "$PASS"

  echo '{"status":"ok","ssid":"'"$SSID"'"}'

  # use same proven trick from channel script
  (sleep 1; /sbin/reboot) >/dev/null 2>&1 &
}

case "$ACTION" in
  get)
    get_wifi
    ;;
  set)
    set_wifi
    ;;
  *)
    echo '{"error":"Unknown action"}'
    ;;
esac
