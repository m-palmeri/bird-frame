#!/usr/bin/env bash
# Daily job: download the life list, rebuild the collage link, and refresh the screen if it changed.
# Run by the bird-frame-update timer. See what it did: systemctl --user status bird-frame-update
set -uo pipefail
APP="$HOME/bird-frame"
DATA="$HOME/.local/share/bird-frame"
mkdir -p "$DATA"
source "$APP/config.env"
cd "$APP"

node fetch-lifelist.mjs "$DATA/lifelist.csv"
code=$?
if [ "$code" != 0 ]; then
  [ "$code" = 10 ] && echo "eBird needs signing in again: run ~/bird-frame/login.sh"
  # Keep going with the last good file if there is one.
  [ -f "$DATA/lifelist.csv" ] || exit "$code"
  echo "Using the last downloaded life list."
fi

if [ -n "${TITLE:-}" ]; then
  NEW=$(node linkgen/make-link.mjs "$DATA/lifelist.csv" --title "$TITLE") || exit 1
else
  NEW=$(node linkgen/make-link.mjs "$DATA/lifelist.csv") || exit 1
fi
OLD=$(cat "$DATA/current-url" 2>/dev/null)
if [ "$NEW" = "$OLD" ]; then
  echo "No change since last time."
  exit 0
fi

echo "$NEW" > "$DATA/current-url"
if [ -e "$DATA/screen-asleep" ]; then
  # A browser started while the screen is off opens at the wrong size, so wait for the next tap:
  # display.sh restarts the browser when the screen wakes.
  touch "$DATA/refresh-pending"
  echo "Collage changed; the screen is asleep, so it refreshes on the next tap."
else
  echo "Collage changed; refreshing the screen."
  pkill -f -- "--user-data-dir=$DATA/kiosk-profile" || true   # kiosk.sh reopens it with the new link
fi
