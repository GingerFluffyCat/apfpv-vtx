#!/bin/sh
echo "Content-type: application/json"
echo ""

# Extract query params
ACTION=$(echo "$QUERY_STRING" | sed -n 's/^.*action=\([^&]*\).*$/\1/p')
RAWVAL=$(echo "$QUERY_STRING" | sed -n 's/^.*value=\([^&]*\).*$/\1/p')

# URL-decode (handles %2F etc.)
urldecode() {
  # BusyBox-safe decode
  str="$1"
  str=${str//+/ }        # + to space (not used here, but safe)
  printf '%b' "${str//%/\\x}"
}

case "$ACTION" in
  get)
    CUR=$(fw_printenv msposd_tty 2>/dev/null | awk -F= '/^msposd_tty=/{print $2}')
    [ -n "$CUR" ] || CUR="standalone"
    printf '{"current":"%s"}' "$CUR"
    ;;
  set)
    VAL=$(urldecode "$RAWVAL")
    case "$VAL" in
      standalone|/dev/ttyS0|/dev/ttyS2|/dev/ttyS1|/dev/ttyS3)
        fw_setenv msposd_tty "$VAL" >/dev/null 2>&1
        /etc/init.d/S99msposd stop >/dev/null 2>&1
        sleep 3
        /etc/init.d/S99msposd start >/dev/null 2>&1
        printf '{"status":"ok","current":"%s"}' "$VAL"
        ;;
      *)
        echo '{"error":"invalid value"}'
        ;;
    esac
    ;;
  *)
    echo '{"error":"Unknown action"}'
    ;;
esac
