#!/bin/sh
echo "Content-type: application/json"
echo ""

ACTION=$(echo "$QUERY_STRING" | sed -n 's/^.*action=\([^&]*\).*$/\1/p')
RAWVAL=$(echo "$QUERY_STRING" | sed -n 's/^.*value=\([^&]*\).*$/\1/p')

urldecode() {
  str="$1"
  str=${str//+/ }
  printf '%b' "${str//%/\\x}"
}

RC_LOCAL="/etc/rc.local"
POLICY_DIR="/sys/devices/system/cpu/cpufreq/policy0"

apply_freq() {
  FREQ="$1"

	if [ "$FREQ" = "none" ]; then
	  # Ensure rc.local exists
	  if [ ! -f "$RC_LOCAL" ]; then
		echo '#!/bin/sh' > "$RC_LOCAL"
		echo 'exit 0' >> "$RC_LOCAL"
		chmod +x "$RC_LOCAL" 2>/dev/null
	  fi

	  # Remove any previous CPU freq lines from rc.local (including old overclock settings)
	  sed -i '/scaling_governor/d;/scaling_min_freq/d;/scaling_max_freq/d' "$RC_LOCAL" 2>/dev/null

	  # Persist baseline (800 MHz, no overclock) in rc.local
	  TMP=$(mktemp)
	  awk '
		/^exit[[:space:]]+0/ { next }
		{ print }
		END {
		  print "echo schedutil > /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"
		  print "echo 800000 > /sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq"
		  print "echo 800000 > /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"
		  print "exit 0"
		}
	  ' "$RC_LOCAL" > "$TMP" && mv "$TMP" "$RC_LOCAL"
	  chmod +x "$RC_LOCAL" 2>/dev/null

	  # Apply baseline immediately
	  if [ -d "$POLICY_DIR" ]; then
		echo schedutil > "$POLICY_DIR/scaling_governor" 2>/dev/null
		echo 800000 > "$POLICY_DIR/scaling_min_freq" 2>/dev/null
		echo 800000 > "$POLICY_DIR/scaling_max_freq" 2>/dev/null
	  fi

	  echo '{"status":"ok","current":"none"}'
	  exit 0
	fi

  if [ -d "$POLICY_DIR" ]; then
    echo performance > "$POLICY_DIR/scaling_governor" 2>/dev/null
    echo "${FREQ}000" > "$POLICY_DIR/scaling_min_freq" 2>/dev/null
    echo "${FREQ}000" > "$POLICY_DIR/scaling_max_freq" 2>/dev/null
  fi

  # clean up any old lines
  sed -i '/scaling_governor/d;/scaling_min_freq/d;/scaling_max_freq/d' "$RC_LOCAL"

  # ensure rc.local ends with correct commands before exit
  TMP=$(mktemp)
  awk -v freq="${FREQ}000" '
    /^exit/ { next }
    { print }
    END {
      print "echo performance > /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"
      print "echo " freq " > /sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq"
      print "echo " freq " > /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"
      print "exit 0"
    }
  ' "$RC_LOCAL" > "$TMP"
  mv "$TMP" "$RC_LOCAL"
  chmod +x "$RC_LOCAL"

  printf '{"status":"ok","current":"%s"}' "$FREQ"
}

get_current() {
  # Try reading current policy frequency
  CUR=$(cat "$POLICY_DIR/scaling_max_freq" 2>/dev/null | grep -Eo '^[0-9]+$')
  if [ -n "$CUR" ]; then
    CURMHZ=$((CUR / 1000))
  else
    CURMHZ="none"
  fi
  printf '{"current":"%s"}' "$CURMHZ"
}

case "$ACTION" in
  get)
    get_current
    ;;
  set)
    VAL=$(urldecode "$RAWVAL")
    case "$VAL" in
      none|850|900|950|1000|1050|1100|1150|1200)
        apply_freq "$VAL"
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
