#!/usr/bin/env bash
# One-time setup on the Pi. Run from the bird-frame folder: ./install.sh
set -euo pipefail
APP="$HOME/bird-frame"
if [ "$(cd "$(dirname "$0")" && pwd)" != "$APP" ]; then
  echo "Put this folder at $APP first (e.g. mv bird-frame ~/), then run it again."; exit 1
fi
cd "$APP"

echo "== Installing Node.js and Chromium (if missing)"
sudo apt-get update -qq
sudo apt-get install -y -qq nodejs npm
command -v chromium >/dev/null || command -v chromium-browser >/dev/null || sudo apt-get install -y -qq chromium
node -e 'const [a]=process.versions.node.split(".");if(+a<20){console.error("Node 20+ needed, found "+process.version);process.exit(1)}'

echo "== Installing the eBird downloader's one dependency"
npm install --omit=dev --no-audit --no-fund --silent

echo "== Daily update timer"
mkdir -p "$HOME/.config/systemd/user"
cp systemd/bird-frame-update.service systemd/bird-frame-update.timer "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now bird-frame-update.timer
sudo loginctl enable-linger "$USER"   # keep the timer running even before the desktop logs in

echo "== Start the frame when the desktop starts"
mkdir -p "$HOME/.config/labwc"
AUTOSTART="$HOME/.config/labwc/autostart"
grep -q 'bird-frame/kiosk.sh' "$AUTOSTART" 2>/dev/null || echo "$APP/kiosk.sh &" >> "$AUTOSTART"

echo "== Keep the screen on, log in automatically"
sudo raspi-config nonint do_blanking 1 || echo "  (couldn't turn off screen blanking; do it in raspi-config > Display Options)"
sudo raspi-config nonint do_boot_behaviour B4 || echo "  (couldn't set desktop autologin; do it in raspi-config > System Options > Boot)"

cat <<MSG

Done. Next, on the Pi's own screen (or over VNC):
  ~/bird-frame/login.sh       sign in to eBird once, tick "Remember me", close the window
Then reboot:  sudo reboot
Check the daily job any time:  journalctl --user -u bird-frame-update -n 30
MSG
