#!/usr/bin/env bash
# Screen sleep and brightness schedule. Started with the desktop (~/.config/labwc/autostart).
# Settings live in config.env and are re-read every minute, so edits apply without a restart.
APP="$HOME/bird-frame"
DATA="$HOME/.local/share/bird-frame"
mkdir -p "$DATA"
exec >>"$DATA/display.log" 2>&1

load_config() {
  SCREEN_OFF_AFTER_MIN=10 DAY_BRIGHTNESS=60 NIGHT_BRIGHTNESS=15 NIGHT_STARTS=21:00 DAY_STARTS=08:00
  # shellcheck source=/dev/null
  source "$APP/config.env"
}
to_minutes() { local h=${1%%:*} m=${1##*:}; echo $((10#$h * 60 + 10#$m)); }
is_night() {
  local now ns ds
  now=$(to_minutes "${1:-$(date +%H:%M)}"); ns=$(to_minutes "$NIGHT_STARTS"); ds=$(to_minutes "$DAY_STARTS")
  if [ "$ns" -gt "$ds" ]; then [ "$now" -ge "$ns" ] || [ "$now" -lt "$ds" ]
  else [ "$now" -ge "$ns" ] && [ "$now" -lt "$ds" ]; fi
}

load_config

# 1. Sleep after inactivity; any touch wakes the screen.
if [ "${SCREEN_OFF_AFTER_MIN:-0}" -gt 0 ]; then
  if command -v swayidle >/dev/null && command -v wlopm >/dev/null; then
    swayidle -w timeout $((SCREEN_OFF_AFTER_MIN * 60)) 'wlopm --off "*"' resume 'wlopm --on "*"' &
    echo "$(date '+%F %T') screen sleeps after $SCREEN_OFF_AFTER_MIN min idle"
  else
    echo "$(date '+%F %T') swayidle or wlopm missing: run ~/bird-frame/install.sh"
  fi
fi

# 2. Brightness schedule (percent of the screen's maximum).
BL=${BIRDFRAME_BACKLIGHT:-$(ls -d /sys/class/backlight/* 2>/dev/null | head -1)}
if [ -z "$BL" ]; then echo "$(date '+%F %T') no backlight control found"; wait; exit 0; fi
MAX=$(cat "$BL/max_brightness")
last=""
while true; do
  load_config
  if is_night; then pct=$NIGHT_BRIGHTNESS; else pct=$DAY_BRIGHTNESS; fi
  want=$((pct * MAX / 100)); [ "$pct" -gt 0 ] && [ "$want" -lt 1 ] && want=1
  if [ "$want" != "$last" ]; then
    if echo "$want" > "$BL/brightness"; then
      echo "$(date '+%F %T') brightness $pct% ($want/$MAX)"; last=$want
    fi
  fi
  sleep 60
done
