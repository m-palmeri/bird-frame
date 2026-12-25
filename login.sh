#!/usr/bin/env bash
# Sign in to eBird once. Run it from the Pi's own terminal, SSH or the Connect remote shell:
# the sign-in window opens on the Pi's screen (use Connect screen sharing to type into it).
APP="$HOME/bird-frame"
cd "$APP" || exit 1

# Point the browser at the Pi's screen, even when run from SSH or the remote shell.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
if [ -z "${WAYLAND_DISPLAY:-}" ]; then
  sock=$(ls "$XDG_RUNTIME_DIR"/wayland-? 2>/dev/null | head -1)
  [ -n "$sock" ] && export WAYLAND_DISPLAY="$(basename "$sock")"
fi
export DISPLAY="${DISPLAY:-:0}"
if [ -z "${WAYLAND_DISPLAY:-}" ]; then
  echo "Can't find the Pi's desktop. Is it logged in to the desktop (not just a text console)?"; exit 1
fi

# Pause the frame so the sign-in window isn't hidden behind it.
pkill -f "$APP/kiosk.sh"; pkill -f kiosk-profile
echo "Opening eBird on the Pi's screen..."
node fetch-lifelist.mjs --login
code=$?

# Bring the frame back, then refresh the collage with the new sign-in.
nohup "$APP/kiosk.sh" >/dev/null 2>&1 &
[ "$code" = 0 ] && "$APP/update.sh"
exit "$code"
