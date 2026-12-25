#!/usr/bin/env bash
# Shows the current collage fullscreen, and restarts the browser if it ever closes.
# Started by the desktop at login (~/.config/labwc/autostart). update.sh restarts it when the link changes.
DATA="$HOME/.local/share/bird-frame"
mkdir -p "$DATA"
PROFILE="$DATA/kiosk-profile"
WAITING="file://$HOME/bird-frame/waiting.html"
BROWSER=$(command -v chromium || command -v chromium-browser)

while true; do
  URL=$(cat "$DATA/current-url" 2>/dev/null)
  [ -n "$URL" ] || URL="$WAITING"
  # Don't offer to "restore pages" after a power cut.
  sed -i 's/"exit_type":"Crashed"/"exit_type":"Normal"/' "$PROFILE/Default/Preferences" 2>/dev/null
  "$BROWSER" "$URL" \
    --kiosk --password-store=basic --user-data-dir="$PROFILE" \
    --noerrdialogs --disable-infobars --no-first-run --disable-session-crashed-bubble \
    --disable-pinch --overscroll-history-navigation=0 --disable-features=TranslateUI \
    --check-for-update-interval=31536000 >/dev/null 2>&1
  sleep 2
done
