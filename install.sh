#!/usr/bin/env bash
# One-time setup on the Pi (safe to run again after a git pull). Run from the bird-frame folder: ./install.sh
set -euo pipefail
APP="$HOME/bird-frame"
if [ "$(cd "$(dirname "$0")" && pwd)" != "$APP" ]; then
  echo "Put this folder at $APP first (e.g. mv bird-frame ~/), then run it again."; exit 1
fi
cd "$APP"

echo "== Installing Node.js, Chromium and the screen tools (if missing)"
sudo apt-get update -qq
sudo apt-get install -y -qq nodejs npm swayidle wlopm
command -v chromium >/dev/null || command -v chromium-browser >/dev/null || sudo apt-get install -y -qq chromium
node -e 'const [a]=process.versions.node.split(".");if(+a<20){console.error("Node 20+ needed, found "+process.version);process.exit(1)}'

echo "== Installing the eBird downloader's one dependency"
npm install --omit=dev --no-audit --no-fund --silent

echo "== Settings"
# Add any settings that are new in this version to config.env, keeping the values already there.
add_setting() {
  grep -q "^$1=" config.env && return
  [ -n "$2" ] && printf '%s\n' "$2" >> config.env
  printf '%s\n' "$1=$3" >> config.env
}
add_setting SCREEN_OFF_AFTER_MIN "# Turn the screen off after this many minutes without a touch (0 = never). A tap wakes it." 10
add_setting DAY_BRIGHTNESS "# Brightness, in percent of the screen's maximum." 60
add_setting NIGHT_BRIGHTNESS "" 15
add_setting NIGHT_STARTS "# When night brightness starts and ends (24-hour clock)." 21:00
add_setting DAY_STARTS "" 08:00

echo "== Daily update timer"
mkdir -p "$HOME/.config/systemd/user"
cp systemd/bird-frame-update.service systemd/bird-frame-update.timer "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now bird-frame-update.timer
sudo loginctl enable-linger "$USER"   # keep the timer running even before the desktop logs in

echo "== Let the frame set the screen brightness without sudo"
echo 'SUBSYSTEM=="backlight", ACTION=="add", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"' \
  | sudo tee /etc/udev/rules.d/90-bird-frame-backlight.rules >/dev/null
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=backlight --action=add
sudo usermod -aG video "$USER"

echo "== Start the frame and the screen schedule when the desktop starts"
mkdir -p "$HOME/.config/labwc"
AUTOSTART="$HOME/.config/labwc/autostart"
touch "$AUTOSTART"
grep -q 'bird-frame/kiosk.sh' "$AUTOSTART" || echo "$APP/kiosk.sh &" >> "$AUTOSTART"
grep -q 'bird-frame/display.sh' "$AUTOSTART" || echo "$APP/display.sh &" >> "$AUTOSTART"

echo "== Desktop autologin; the frame handles screen sleep itself"
sudo raspi-config nonint do_blanking 1 || echo "  (couldn't turn off the system's screen blanking; do it in raspi-config > Display Options)"
sudo raspi-config nonint do_boot_behaviour B4 || echo "  (couldn't set desktop autologin; do it in raspi-config > System Options > Boot)"

cat <<MSG

Done. If you haven't signed in to eBird yet, on the Pi's own screen (or over screen sharing):
  ~/bird-frame/login.sh       sign in once, tick "Remember me", close the window
Then reboot:  sudo reboot
Screen schedule settings: ~/bird-frame/config.env   (log: ~/.local/share/bird-frame/display.log)
Check the daily job any time:  systemctl --user status bird-frame-update
MSG
