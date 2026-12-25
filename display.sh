#!/usr/bin/env bash
# Screen sleep and brightness schedule. Started with the desktop (~/.config/labwc/autostart).
# Settings live in config.env and are re-read on every check, so edits apply without a restart.
#
#   display.sh           run the screen sleep helper and the brightness schedule (at login)
#   display.sh --apply   set the brightness for right now, once (used when the screen wakes)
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

BL=${BIRDFRAME_BACKLIGHT:-$(ls -d /sys/class/backlight/* 2>/dev/null | head -1)}
ASLEEP="$DATA/screen-asleep"      # exists while the screen is off
PENDING="$DATA/refresh-pending"   # an update changed the collage while the screen was off

# Set the brightness the schedule wants, if the screen isn't already there. Compares with the
# screen's actual value every time, because waking the screen resets it to full brightness.
# Does nothing while the screen is asleep, since writing a brightness would light it up again.
apply_brightness() {
  [ -n "$BL" ] || return 0
  [ -e "$ASLEEP" ] && return 0   # screen is asleep: leave it dark
  load_config
  local max pct want cur
  max=$(cat "$BL/max_brightness")
  if is_night; then pct=$NIGHT_BRIGHTNESS; else pct=$DAY_BRIGHTNESS; fi
  [ "$pct" -gt 100 ] && pct=100; [ "$pct" -lt 0 ] && pct=0
  want=$((pct * max / 100)); [ "$pct" -gt 0 ] && [ "$want" -lt 1 ] && want=1
  cur=$(cat "$BL/brightness")
  if [ "$cur" != "$want" ] && echo "$want" > "$BL/brightness"; then
    echo "$(date '+%F %T') brightness $pct% ($want/$max, was $cur)"
  fi
}

# Called by swayidle when the screen wakes.
if [ "${1:-}" = "--apply" ]; then
  apply_brightness
  # An update changed the collage while the screen was asleep: restart the browser now that the screen is on.
  if [ -e "$PENDING" ]; then
    rm -f "$PENDING"
    pkill -f -- "--user-data-dir=$DATA/kiosk-profile"
    echo "$(date '+%F %T') refreshed the collage after waking"
  fi
  exit 0
fi

load_config
rm -f "$ASLEEP" "$PENDING"   # a fresh login starts awake, with a fresh browser
[ -n "$BL" ] || echo "$(date '+%F %T') no backlight control found"

# 1. Sleep after inactivity; any touch wakes the screen, then the brightness is set right away.
if [ "${SCREEN_OFF_AFTER_MIN:-0}" -gt 0 ]; then
  if command -v swayidle >/dev/null && command -v wlopm >/dev/null; then
    swayidle -w timeout $((SCREEN_OFF_AFTER_MIN * 60)) "touch '$ASLEEP'; wlopm --off '*'" \
      resume "rm -f '$ASLEEP'; wlopm --on '*'; sleep 0.5; '$APP/display.sh' --apply" &
    echo "$(date '+%F %T') screen sleeps after $SCREEN_OFF_AFTER_MIN min idle"
  else
    echo "$(date '+%F %T') swayidle or wlopm missing: run ~/bird-frame/install.sh"
  fi
fi

# 2. Brightness schedule: check every 20 seconds.
while true; do
  apply_brightness
  sleep 20
done
